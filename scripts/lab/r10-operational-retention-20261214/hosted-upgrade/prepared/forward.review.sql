BEGIN;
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
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_WRONG_TARGET';END IF;
 IF current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_BODY_CHECKS_REQUIRED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR NOT (private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL AND private.retention_need_binding() IS NULL AND private.retention_legal_consent_binding() IS NULL AND private.retention_agreement_binding() IS NULL)
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_REQUIRES_UNBOUND_UNATTESTED_SOURCE';END IF;
 IF EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state<>'CLOSED')
 OR EXISTS(SELECT 1 FROM private.account_closure_requests WHERE state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.retention_jobs WHERE status='CLAIMED' AND lease_until>clock_timestamp())
 OR EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE state='DISPATCHED')
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_ACTIVE_PRIVACY_WORK';END IF;
END $target$;
DO $engine$ BEGIN
 IF current_setting('server_version_num')::integer<>170011
 OR current_setting('composite_type_mismatch',true) IS DISTINCT FROM NULL
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_ENGINE_CHANGED';END IF;
END $engine$;
DO $ledger$ BEGIN IF EXISTS(SELECT 1 FROM supabase_migrations.schema_migrations WHERE name='r10_operational_retention_20261214') THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_ALREADY_APPLIED';END IF;END $ledger$;
LOCK TABLE private.retention_jobs,private.retention_storage_actions,public.agreement_execution IN ACCESS EXCLUSIVE MODE;
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
 WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_WRONG_TARGET';END IF;
 IF current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_BODY_CHECKS_REQUIRED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR NOT (private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL AND private.retention_need_binding() IS NULL AND private.retention_legal_consent_binding() IS NULL AND private.retention_agreement_binding() IS NULL)
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_REQUIRES_UNBOUND_UNATTESTED_SOURCE';END IF;
 IF EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state<>'CLOSED')
 OR EXISTS(SELECT 1 FROM private.account_closure_requests WHERE state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.retention_jobs WHERE status='CLAIMED' AND lease_until>clock_timestamp())
 OR EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE state='DISPATCHED')
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_ACTIVE_PRIVACY_WORK';END IF;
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
IF observed IS DISTINCT FROM expected THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_FULL_CATALOG_DRIFT' USING DETAIL='QUALIFIED812';END IF;
FOR entry IN SELECT * FROM jsonb_each_text('{"event_triggers":"ed22376d551ccd4a1c76740b83d57b476dfca81643f95dfdace6044cd7530c74","function_definitions":"c068313e86ad24c93558873fda15ef9d83753810c7f571e535b118881bcc7bd2","sequences":"06f86dc6d418a8471afa428b772b61fc49e04a22df20454a608b6a053e66fe70","view_definitions":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"}'::jsonb) LOOP
 IF encode(sha256(convert_to((actual->entry.key)::text,'UTF8')),'hex') IS DISTINCT FROM entry.value THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXTRA_METADATA_DRIFT' USING DETAIL=entry.key;END IF;
END LOOP;END $catalog$;
CREATE TEMP TABLE operational_hosted_before ON COMMIT DROP AS SELECT (SELECT coalesce(jsonb_agg(jsonb_build_object('relation',c.oid::regclass::text,'relnatts',c.relnatts,'attributes',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid)) ORDER BY c.oid::regclass::text),'[]'::jsonb) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m')) physical,jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'exportProjectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),'sourceAttestations',(SELECT count(*) FROM private.closure_source_v5),
 'erasureAttestations',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'bindingsUnbound',private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL AND private.retention_need_binding() IS NULL AND private.retention_legal_consent_binding() IS NULL AND private.retention_agreement_binding() IS NULL,'bindingsChecked',7) seals;
-- Separate successor to the declared 812-routine Agreement content source.
-- One existing retention queue and Storage owner; no new scheduler or table.
ALTER TABLE private.retention_jobs
 ADD COLUMN media_relation text,
 ADD COLUMN media_asset_id uuid;
ALTER TABLE private.retention_jobs
 DROP CONSTRAINT retention_jobs_dataset_check,
 DROP CONSTRAINT retention_jobs_subject_check,
 DROP CONSTRAINT retention_jobs_attempt_number_check,
 DROP CONSTRAINT retention_jobs_mutation_certificate_check,
 ADD CONSTRAINT retention_jobs_dataset_check CHECK
  (dataset IN('AI_ABANDONED_UNBOUND','NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED')),
 ADD CONSTRAINT retention_jobs_subject_check CHECK (
  (dataset='AI_ABANDONED_UNBOUND' AND conversation_id IS NOT NULL AND need_id IS NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_relation IS NULL AND media_asset_id IS NULL AND phase='RETENTION_END')
  OR(dataset='NEED_TERMINAL_UNAGREED' AND conversation_id IS NULL AND need_id IS NOT NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_relation IS NULL AND media_asset_id IS NULL AND phase IN('PURPOSE_END','RETENTION_END'))
  OR(dataset='AGREEMENT_MESSAGES' AND conversation_id IS NULL AND need_id IS NULL
   AND ((agreement_id IS NOT NULL)<>(group_id IS NOT NULL)) AND media_relation IS NULL AND media_asset_id IS NULL AND phase='RETENTION_END')
  OR(dataset='MEDIA_UPLOAD_UNFINISHED' AND conversation_id IS NULL AND need_id IS NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_asset_id IS NOT NULL
   AND media_relation IS NOT NULL AND media_relation IN('private.owned_media_assets','private.agreement_photo_uploads_v5',
    'private.agreement_voice_uploads_v1','private.group_media_uploads_v5') AND phase='RETENTION_END')),
 ADD CONSTRAINT retention_jobs_attempt_number_check CHECK
  (attempt_number>=1 AND(dataset IN('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED') OR attempt_number<=5)),
 ADD CONSTRAINT retention_jobs_mutation_certificate_check CHECK
  (mutation_certificate IS NULL OR(dataset IN('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED')
   AND status='CLAIMED' AND jsonb_typeof(mutation_certificate)='object' AND octet_length(mutation_certificate::text)<=8192)),
 ADD CONSTRAINT retention_jobs_media_subject_key UNIQUE(media_relation,media_asset_id);

CREATE INDEX owned_media_unfinished_retention_idx ON private.owned_media_assets(created_at,id)
 WHERE state IN('PROCESSING','STAGED');
CREATE INDEX agreement_photo_unfinished_retention_idx ON private.agreement_photo_uploads_v5(admitted_at,id)
 WHERE state IN('PROCESSING','STAGED') AND admitted_at IS NOT NULL;
CREATE INDEX agreement_voice_unfinished_retention_idx ON private.agreement_voice_uploads_v1(admitted_at,id)
 WHERE state IN('PROCESSING','STAGED') AND admitted_at IS NOT NULL;
CREATE INDEX group_media_unfinished_retention_idx ON private.group_media_uploads_v5(admitted_at,id)
 WHERE state IN('PROCESSING','STAGED');

CREATE INDEX retention_upload_retired_path_idx ON private.retention_jobs((source_scope->>'objectPath'))
 WHERE dataset='MEDIA_UPLOAD_UNFINISHED' AND source_scope->>'objectPath' IS NOT NULL;

CREATE OR REPLACE FUNCTION private.retention_upload_binding()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;m jsonb;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 SELECT retention_execution->'unfinishedUpload' INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF m IS DISTINCT FROM '{"schemaVersion":1,"adapterVersion":"R53_UNFINISHED_UPLOAD_V1","dataset":"MEDIA_UPLOAD_UNFINISHED","dataClass":"MEDIA_OBJECTS","action":"DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT","trigger":"SERVER_UPLOAD_ADMISSION","retentionSeconds":86400,"scope":"PROCESSING_STAGED_ONLY"}'::jsonb
 OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes WHERE code='MEDIA_OBJECTS' AND active AND required)
 OR NOT EXISTS(SELECT 1 FROM private.retention_policy_rules WHERE policy_id=(b->>'policyId')::uuid AND data_class='MEDIA_OBJECTS')
 THEN RETURN NULL;END IF;
 RETURN b||jsonb_build_object('dataset','MEDIA_UPLOAD_UNFINISHED','retentionSeconds',86400);
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_document(r text,aid uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE d jsonb;
BEGIN
 IF r IS NULL OR r NOT IN('private.owned_media_assets','private.agreement_photo_uploads_v5',
  'private.agreement_voice_uploads_v1','private.group_media_uploads_v5') OR aid IS NULL THEN RETURN NULL;END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1',r::regclass) INTO d USING aid;
 RETURN d;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_candidate(r text,aid uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE d jsonb;material jsonb;own uuid;parties uuid[];clock_at timestamptz;due_at timestamptz;bucket text;expected_path text;
 a public.agreements;g private.group_conversations_v5;
BEGIN
 d:=private.retention_upload_document(r,aid);
 IF d IS NULL OR d->>'state' NOT IN('PROCESSING','STAGED') THEN RETURN NULL;END IF;
 own:=(d->>'account_id')::uuid;parties:=ARRAY[own];
 clock_at:=(CASE WHEN r='private.owned_media_assets' THEN d->>'created_at' ELSE d->>'admitted_at' END)::timestamptz;
 IF clock_at IS NULL OR NOT isfinite(clock_at) THEN RETURN NULL;END IF;
 due_at:=clock_at+interval '86400 seconds';
 IF r='private.owned_media_assets' THEN
  IF d->>'scope'='TASK' THEN
   IF NOT EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=(d->>'conversation_id')::uuid AND account_id=own
    AND purpose='NEED_INTAKE' AND fact_schema_version='NEED_FACT_V2') THEN RETURN NULL;END IF;
  ELSIF d->>'scope'='AVATAR' THEN
   IF NOT EXISTS(SELECT 1 FROM public.app_profiles WHERE id=(d->>'profile_id')::uuid AND account_id=own) THEN RETURN NULL;END IF;
  ELSE RETURN NULL;END IF;
  bucket:='profile-media';expected_path:=own::text||'/v5/'||aid::text||'/'||(d->>'sanitized_sha256')||'.jpg';
 ELSIF r IN('private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1') THEN
  SELECT * INTO a FROM public.agreements WHERE id=(d->>'agreement_id')::uuid;
  IF NOT FOUND OR own NOT IN(a.requester_account_id,a.worker_account_id)
   OR NOT EXISTS(SELECT 1 FROM public.agreement_versions WHERE agreement_id=a.id AND version=(d->>'agreement_version')::integer)
  THEN RETURN NULL;END IF;
  parties:=ARRAY[a.requester_account_id,a.worker_account_id];
  bucket:=CASE WHEN r='private.agreement_photo_uploads_v5' THEN 'profile-media' ELSE 'agreement-voice' END;
  expected_path:=own::text||CASE WHEN r='private.agreement_photo_uploads_v5' THEN '/agreement-v5/' ELSE '/agreement-voice-v1/' END
   ||aid::text||'/'||CASE WHEN r='private.agreement_photo_uploads_v5' THEN d->>'sanitized_sha256' ELSE d->>'validated_sha256' END
   ||CASE WHEN r='private.agreement_photo_uploads_v5' THEN '.jpg' ELSE '.m4a' END;
 ELSE
  SELECT * INTO g FROM private.group_conversations_v5 WHERE id=(d->>'group_id')::uuid;
  IF NOT FOUND OR(own<>g.requester_account_id AND NOT EXISTS(SELECT 1 FROM private.group_memberships_v5
   WHERE group_id=g.id AND account_id=own)) THEN RETURN NULL;END IF;
  parties:=ARRAY[own,g.requester_account_id];
  IF d->>'kind' NOT IN('PHOTO','VOICE') THEN RETURN NULL;END IF;
  bucket:=CASE d->>'kind' WHEN 'PHOTO' THEN 'profile-media' ELSE 'agreement-voice' END;
  expected_path:=own::text||CASE d->>'kind' WHEN 'PHOTO' THEN '/group-photo-v5/' ELSE '/group-voice-v5/' END
   ||aid::text||'/'||(d->>'sanitized_sha256')||CASE d->>'kind' WHEN 'PHOTO' THEN '.jpg' ELSE '.m4a' END;
 END IF;
 IF(d->>'storage_path' IS NOT NULL AND d->>'storage_path' IS DISTINCT FROM expected_path)
  OR(d->>'state'='STAGED' AND d->>'storage_path' IS NULL) THEN RETURN NULL;END IF;
 SELECT array_agg(DISTINCT value ORDER BY value) INTO parties FROM unnest(parties) AS u(value);
 material:=jsonb_build_object('schema','R53_UNFINISHED_UPLOAD_V1','relation',r,'assetId',aid,'accountId',own,
  'admittedAt',clock_at,'dueAt',due_at,'bucket',bucket,'objectPath',d->'storage_path','parties',to_jsonb(parties),'document',d);
 RETURN material||jsonb_build_object('sha256',encode(extensions.digest(material::text,'sha256'),'hex'),'due',due_at<=clock_timestamp());
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_blocker(v jsonb)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE own uuid;aid uuid;d jsonb;p text;cid uuid;
BEGIN
 IF v IS NULL THEN RETURN 'SOURCE_CHANGED';END IF;
 own:=(v->>'accountId')::uuid;aid:=(v->>'assetId')::uuid;d:=v->'document';p:=v->>'objectPath';
 cid:=CASE WHEN v->>'relation'='private.owned_media_assets' AND d->>'scope'='TASK' THEN(d->>'conversation_id')::uuid END;
 IF private.closure_account_restricted(own) OR EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING')
 THEN RETURN 'SOURCE_CHANGED';END IF;
 -- Preserve one existing cleanup owner. A previously queued Need/Agreement
 -- action must finish its row before this unfinished-upload owner can retire it.
 IF p IS NOT NULL AND EXISTS(SELECT 1 FROM private.retention_storage_actions a
  JOIN private.retention_jobs j ON j.id=a.job_id
  WHERE a.account_id=own AND a.asset_id=aid AND a.object_path=p
   AND j.dataset IN('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES') AND j.status<>'SUCCEEDED')
 THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.account_id=own AND h.active
  AND(h.conversation_id IS NULL OR h.conversation_id=cid))
 OR EXISTS(SELECT 1 FROM private.media_evidence_refs_v5 WHERE asset_id=aid)
 OR EXISTS(SELECT 1 FROM private.media_evidence_gaps_v5 WHERE account_id=own)
 OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE account_id=own AND state='UNRESOLVED')
 THEN RETURN 'HELD';END IF;
 IF d->>'attached_message_id' IS NOT NULL OR d->>'avatar_apply_receipt' IS NOT NULL
 OR EXISTS(SELECT 1 FROM public.agreement_messages WHERE aid=ANY(photo_asset_ids) OR voice_asset_id=aid)
 OR EXISTS(SELECT 1 FROM private.group_messages_v5 WHERE media_asset_id=aid) THEN RETURN 'SHARED_REFERENCE';END IF;
 IF p IS NOT NULL AND(
  EXISTS(SELECT 1 FROM public.needs WHERE p=ANY(public_photo_paths))
  OR EXISTS(SELECT 1 FROM private.need_publication_decisions WHERE p=ANY(public_media_refs))
  OR EXISTS(SELECT 1 FROM public.app_profiles WHERE avatar_path=p
   OR jsonb_path_exists(portfolio,'$.** ? (@ == $path)',jsonb_build_object('path',p)))
  OR EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE fact_key='need.public_photo_paths'
   AND jsonb_path_exists(fact_value,'$.** ? (@ == $path)',jsonb_build_object('path',p)))
  OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5
   WHERE jsonb_path_exists(assets,'$.** ? (@ == $path)',jsonb_build_object('path',p)))
  OR EXISTS(SELECT 1 FROM private.owned_media_assets WHERE storage_path=p AND(v->>'relation'<>'private.owned_media_assets' OR id<>aid))
 ) THEN RETURN 'SHARED_REFERENCE';END IF;
 RETURN NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_lock(r text,aid uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE v jsonb;d jsonb;own uuid;u uuid;locked jsonb;
BEGIN
 v:=private.retention_upload_candidate(r,aid);IF v IS NULL THEN RETURN false;END IF;
 own:=(v->>'accountId')::uuid;d:=v->'document';
 FOR u IN SELECT value::uuid FROM jsonb_array_elements_text(v->'parties') ORDER BY value LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(u))
   OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||u::text,0)) THEN RETURN false;END IF;
 END LOOP;
 IF r='private.owned_media_assets' THEN
  IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:media-upload:'||own::text||':'||(d->>'client_request_id'),130))
  THEN RETURN false;END IF;
  IF d->>'scope'='TASK' THEN
   PERFORM 1 FROM public.ai_conversations WHERE id=(d->>'conversation_id')::uuid AND account_id=own FOR UPDATE SKIP LOCKED;
  ELSE
   PERFORM 1 FROM public.app_profiles WHERE id=(d->>'profile_id')::uuid AND account_id=own FOR UPDATE SKIP LOCKED;
  END IF;
  IF NOT FOUND THEN RETURN false;END IF;
 ELSIF r IN('private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1') THEN
  IF r='private.agreement_photo_uploads_v5' THEN
   IF NOT pg_try_advisory_xact_lock(private.agreement_photo_key_v5(own)) THEN RETURN false;END IF;
  ELSE
   IF NOT pg_try_advisory_xact_lock(private.agreement_voice_key_v1(own)) THEN RETURN false;END IF;
  END IF;
  PERFORM 1 FROM public.agreements WHERE id=(d->>'agreement_id')::uuid FOR SHARE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
 ELSE
  PERFORM 1 FROM private.group_conversations_v5 WHERE id=(d->>'group_id')::uuid FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:group-media:'||own::text||':'||(d->>'client_request_id'),137))
  THEN RETURN false;END IF;
 END IF;
 IF NOT pg_try_advisory_xact_lock(private.media_evidence_key_v5(own)) THEN RETURN false;END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1 FOR UPDATE SKIP LOCKED',r::regclass) INTO locked USING aid;
 IF locked IS NULL THEN RETURN false;END IF;
 v:=private.retention_upload_candidate(r,aid);
 RETURN v IS NOT NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_retired(r text,aid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 -- A job is created only after the real24h clock and all scoped guards pass
 -- under producer/reference locks. Its opaque identity persists after cleanup.
 -- Retirement never reactivates merely because a policy or source later changes.
 SELECT EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
  AND media_relation=r AND media_asset_id=aid);
$function$;

CREATE OR REPLACE FUNCTION private.retention_upload_project(r text,d jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE p jsonb;
BEGIN
 IF d IS NULL OR NOT private.retention_upload_retired(r,(d->>'id')::uuid) THEN RETURN d;END IF;
 p:=jsonb_build_object('state','FAILED','storage_path',NULL,'byte_size',NULL,
  'dispatch_state','NOT_DISPATCHED','dispatch_outcome',NULL);
 CASE r
 WHEN 'private.owned_media_assets' THEN
  p:=p||jsonb_build_object('selected',false,'sanitized_sha256',NULL,'width',NULL,'height',NULL,
   'avatar_source_marker',NULL,'avatar_apply_receipt',NULL);
 WHEN 'private.agreement_photo_uploads_v5' THEN
  p:=p||jsonb_build_object('sanitized_sha256',NULL,'width',NULL,'height',NULL);
 WHEN 'private.agreement_voice_uploads_v1' THEN
  p:=p||jsonb_build_object('validated_sha256',NULL,'duration_ms',NULL,'failure_reason',NULL);
 WHEN 'private.group_media_uploads_v5' THEN
  p:=p||jsonb_build_object('sanitized_sha256',NULL,'width',NULL,'height',NULL,'duration_ms',NULL,
   'dispatch_deadline',NULL,'failure_reason',NULL);
 ELSE RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';
 END CASE;
 -- This is the public terminal view while physical absence is pending, and
 -- the same fixed physical patch after verification. Never invent CANCELLED,
 -- REJECTED, a user cancellation time, or an earlier input/admission identity.
 RETURN d||p;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_mutation_allowed(rel oid,op text,before_row jsonb,after_row jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;
BEGIN
 IF op<>'UPDATE' OR after_row IS NULL OR NOT(rel IN('private.owned_media_assets'::regclass,
  'private.agreement_photo_uploads_v5'::regclass,'private.agreement_voice_uploads_v1'::regclass,'private.group_media_uploads_v5'::regclass))
 THEN RETURN false;END IF;
 SELECT mutation_certificate INTO c FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED' AND status='CLAIMED'
  AND mutation_certificate->>'backendPid'=pg_backend_pid()::text AND mutation_certificate->>'transactionId'=txid_current()::text
  AND mutation_certificate->>'relationOid'=rel::text AND mutation_certificate->>'operation'=op
  AND mutation_certificate->>'beforeSha256'=encode(extensions.digest(before_row::text,'sha256'),'hex');
 RETURN FOUND AND c IS NOT NULL AND c->>'afterSha256'=encode(extensions.digest(after_row::text,'sha256'),'hex');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_row_fence()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE before_row jsonb:=to_jsonb(OLD);after_row jsonb:=CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END;
BEGIN
 IF private.retention_upload_mutation_allowed(TG_RELID,TG_OP,before_row,after_row)
 OR(NOT EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
   AND media_relation=TG_TABLE_SCHEMA||'.'||TG_TABLE_NAME AND media_asset_id=OLD.id AND status<>'SUCCEEDED')
  AND(private.retention_need_mutation_allowed(TG_RELID,TG_OP,before_row,after_row)
   OR private.retention_agreement_mutation_allowed(TG_RELID,TG_OP,before_row,after_row)))
 OR(auth.role()='service_role' AND private.closure_redaction_allowed_v5(TG_RELID,TG_OP,before_row,after_row))
 THEN IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;END IF;
 IF private.retention_upload_retired(TG_TABLE_SCHEMA||'.'||TG_TABLE_NAME,OLD.id) THEN
  RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_apply_row(jid uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;before_row jsonb;after_row jsonb;assignments text;changed integer;
BEGIN
 SELECT * INTO j FROM private.retention_jobs WHERE id=jid FOR UPDATE;
 IF NOT FOUND OR j.dataset<>'MEDIA_UPLOAD_UNFINISHED' OR j.status<>'CLAIMED' OR j.lease_until<=clock_timestamp()
 THEN RAISE EXCEPTION 'RETENTION_MUTATION_INVALID' USING ERRCODE='42501';END IF;
 b:=private.retention_upload_binding();v:=private.retention_upload_candidate(j.media_relation,j.media_asset_id);
 IF b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 OR NOT coalesce(private.retention_ai_source_ready(),false)
 OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256 OR v->'due' IS DISTINCT FROM 'true'::jsonb
 OR private.retention_upload_blocker(v) IS NOT NULL
 THEN RAISE EXCEPTION 'RETENTION_MUTATION_INVALID' USING ERRCODE='42501';END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1 FOR UPDATE',j.media_relation::regclass)
  INTO before_row USING j.media_asset_id;
 IF before_row IS DISTINCT FROM v->'document' THEN RETURN false;END IF;
 IF before_row->>'storage_path' IS NOT NULL AND(
  NOT EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE job_id=j.id AND asset_id=j.media_asset_id
   AND bucket=v->>'bucket' AND object_path=before_row->>'storage_path' AND state='VERIFIED')
  OR EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=v->>'bucket' AND name=before_row->>'storage_path'))
 THEN RETURN false;END IF;
 after_row:=private.retention_upload_project(j.media_relation,before_row);
 IF after_row IS NULL OR after_row=before_row OR after_row->>'state'<>'FAILED' THEN RETURN false;END IF;
 UPDATE private.retention_jobs SET mutation_certificate=jsonb_build_object('backendPid',pg_backend_pid(),'transactionId',txid_current()::text,
  'relationOid',j.media_relation::regclass::oid::text,'operation','UPDATE',
  'beforeSha256',encode(extensions.digest(before_row::text,'sha256'),'hex'),
  'afterSha256',encode(extensions.digest(after_row::text,'sha256'),'hex')) WHERE id=j.id;
 SELECT string_agg(format('%1$I=x.%1$I',key),',' ORDER BY key) INTO assignments
  FROM jsonb_each(after_row) WHERE value IS DISTINCT FROM before_row->key;
 EXECUTE format('UPDATE %s t SET %s FROM jsonb_populate_record(NULL::%s,$3) x WHERE t.id=$1 AND to_jsonb(t)=$2',
  j.media_relation::regclass,assignments,j.media_relation::regclass) USING j.media_asset_id,before_row,after_row;
 GET DIAGNOSTICS changed=ROW_COUNT;
 UPDATE private.retention_jobs SET mutation_certificate=NULL WHERE id=j.id;
 RETURN changed=1;
END $function$;

CREATE OR REPLACE FUNCTION private.claim_upload_retention_job(p_account_id uuid DEFAULT NULL::uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;c record;v jsonb;j private.retention_jobs;token uuid;moment timestamptz;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 b:=private.retention_upload_binding();IF b IS NULL THEN RETURN jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');END IF;
 FOR c IN
  WITH due AS(
   SELECT 'private.owned_media_assets'::text relation_name,id,account_id,created_at admitted_at
    FROM private.owned_media_assets WHERE state IN('PROCESSING','STAGED') AND created_at<=statement_timestamp()-interval '86400 seconds'
   UNION ALL SELECT 'private.agreement_photo_uploads_v5',id,account_id,admitted_at FROM private.agreement_photo_uploads_v5
    WHERE state IN('PROCESSING','STAGED') AND admitted_at<=statement_timestamp()-interval '86400 seconds'
   UNION ALL SELECT 'private.agreement_voice_uploads_v1',id,account_id,admitted_at FROM private.agreement_voice_uploads_v1
    WHERE state IN('PROCESSING','STAGED') AND admitted_at<=statement_timestamp()-interval '86400 seconds'
   UNION ALL SELECT 'private.group_media_uploads_v5',id,account_id,admitted_at FROM private.group_media_uploads_v5
    WHERE state IN('PROCESSING','STAGED') AND admitted_at<=statement_timestamp()-interval '86400 seconds')
  SELECT d.*,coalesce(j0.next_attempt_at,'-infinity'::timestamptz) retry_at FROM due d
   LEFT JOIN private.retention_jobs j0 ON j0.dataset='MEDIA_UPLOAD_UNFINISHED' AND j0.media_relation=d.relation_name AND j0.media_asset_id=d.id
   WHERE(p_account_id IS NULL OR d.account_id=p_account_id) AND NOT private.closure_account_restricted(d.account_id)
    AND(j0.id IS NULL OR(j0.status<>'SUCCEEDED' AND coalesce(j0.next_attempt_at,'-infinity'::timestamptz)<=clock_timestamp()
     AND(j0.status<>'CLAIMED' OR j0.lease_until<=clock_timestamp())))
   ORDER BY retry_at,d.admitted_at,d.relation_name,d.id
 LOOP
  -- No pre-lock LIMIT: a protected/busy prefix cannot hide an independent
  -- due upload. The existing maintenance owner bounds actual claimed work.
  IF NOT private.retention_upload_lock(c.relation_name,c.id) THEN CONTINUE;END IF;
  v:=private.retention_upload_candidate(c.relation_name,c.id);
  IF v IS NULL OR v->'due' IS DISTINCT FROM 'true'::jsonb OR private.retention_upload_blocker(v) IS NOT NULL THEN CONTINUE;END IF;
  SELECT * INTO j FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
   AND media_relation=c.relation_name AND media_asset_id=c.id FOR UPDATE;
  moment:=clock_timestamp();
  IF FOUND AND(j.status='SUCCEEDED' OR j.next_attempt_at>moment OR(j.status='CLAIMED' AND j.lease_until>moment)) THEN CONTINUE;END IF;
  token:=gen_random_uuid();
  IF j.id IS NULL THEN
   -- This committed row is also the permanent original-command retirement
   -- fence. It is created only after exact admission under all producer locks.
   INSERT INTO private.retention_jobs(account_id,media_relation,media_asset_id,dataset,phase,status,attempt_id,attempt_number,
    lease_until,policy_id,policy_sha256,source_sha256,source_scope,due_at)
   VALUES(c.account_id,c.relation_name,c.id,'MEDIA_UPLOAD_UNFINISHED','RETENTION_END','CLAIMED',token,1,
    moment+interval '120 seconds',(b->>'policyId')::uuid,b->>'sha256',v->>'sha256',v,(v->>'dueAt')::timestamptz)
   RETURNING * INTO j;
  ELSE
   UPDATE private.retention_jobs SET status='CLAIMED',attempt_id=token,attempt_number=attempt_number+1,
    lease_until=moment+interval '120 seconds',policy_id=(b->>'policyId')::uuid,policy_sha256=b->>'sha256',
    source_sha256=v->>'sha256',source_scope=v,due_at=(v->>'dueAt')::timestamptz,
    next_attempt_at=NULL,last_code=NULL,result=NULL,mutation_certificate=NULL,updated_at=moment WHERE id=j.id RETURNING * INTO j;
  END IF;
  RETURN jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,
   'dataset',j.dataset,'phase',j.phase,'policyVersion',b->>'policyVersion');
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.execute_upload_retention_job(p_job_id uuid,p_attempt_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;code text;v_result jsonb;finished boolean:=false;pending boolean:=false;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id AND dataset='MEDIA_UPLOAD_UNFINISHED';
 IF NOT FOUND OR j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 IF NOT private.retention_upload_lock(j.media_relation,j.media_asset_id) THEN
  RETURN jsonb_build_object('jobId',j.id,'dataset',j.dataset,'status','WAITING','code','SOURCE_CHANGED','idempotentReplay',false);
 END IF;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 b:=private.retention_upload_binding();v:=private.retention_upload_candidate(j.media_relation,j.media_asset_id);
 code:=CASE WHEN j.status<>'CLAIMED' OR j.lease_until<=clock_timestamp() THEN 'LEASE_EXPIRED'
  WHEN b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 THEN 'POLICY_CHANGED'
  WHEN NOT coalesce(private.retention_ai_source_ready(),false) OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256
   OR v->'due' IS DISTINCT FROM 'true'::jsonb THEN 'SOURCE_CHANGED'
  ELSE private.retention_upload_blocker(v) END;
 IF code IS NOT NULL THEN
  v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'status','BLOCKED','code',code,'idempotentReplay',false);
  UPDATE private.retention_jobs SET status='BLOCKED',last_code=code,result=v_result,mutation_certificate=NULL,
   next_attempt_at=clock_timestamp()+interval '60 seconds',updated_at=clock_timestamp() WHERE id=j.id;
  RETURN v_result;
 END IF;
 IF v->>'objectPath' IS NOT NULL THEN
  INSERT INTO private.retention_storage_actions(job_id,account_id,asset_id,bucket,object_path)
   VALUES(j.id,j.account_id,j.media_asset_id,v->>'bucket',v->>'objectPath') ON CONFLICT(job_id,bucket,object_path) DO NOTHING;
 END IF;
 pending:=EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE job_id=j.id AND state<>'VERIFIED');
 IF NOT pending THEN finished:=private.retention_upload_apply_row(j.id);END IF;
 code:=CASE WHEN pending THEN 'STORAGE_PENDING' WHEN NOT finished THEN 'SOURCE_CHANGED' END;
 v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'phase',j.phase,
  'status',CASE WHEN finished THEN 'SUCCEEDED' ELSE 'WAITING' END,'code',code,
  'mediaRecordMinimized',finished,'storagePending',pending,'receiptPreserved',true,'idempotentReplay',false);
 UPDATE private.retention_jobs SET status=CASE WHEN finished THEN 'SUCCEEDED' ELSE 'WAITING' END,last_code=code,
  result=v_result,mutation_certificate=NULL,source_scope=CASE WHEN finished THEN source_scope-'document' ELSE source_scope END,
  next_attempt_at=CASE WHEN NOT finished THEN clock_timestamp()+interval '60 seconds' END,
  updated_at=clock_timestamp() WHERE id=j.id;
 RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_maintenance(p_batch integer DEFAULT 25)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE i integer;j jsonb;r jsonb;finished integer:=0;deferred integer:=0;
BEGIN
 FOR i IN 1..greatest(1,least(coalesce(p_batch,25),25)) LOOP
  j:=private.claim_upload_retention_job();IF j->>'kind'<>'CLAIMED' THEN EXIT;END IF;
  r:=private.execute_upload_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
  IF r->>'status'='SUCCEEDED' THEN finished:=finished+1;ELSE deferred:=deferred+1;END IF;
 END LOOP;
 RETURN jsonb_build_object('minimizedUploads',finished,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_storage_authorized(j private.retention_jobs,a private.retention_storage_actions)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;v jsonb;
BEGIN
 IF j.id IS NULL OR j.dataset IS DISTINCT FROM 'MEDIA_UPLOAD_UNFINISHED' OR j.phase IS DISTINCT FROM 'RETENTION_END'
 OR j.status IS DISTINCT FROM 'WAITING' OR j.last_code IS DISTINCT FROM 'STORAGE_PENDING'
 OR a.job_id IS DISTINCT FROM j.id OR a.account_id IS DISTINCT FROM j.account_id OR a.asset_id IS DISTINCT FROM j.media_asset_id
 THEN RETURN false;END IF;
 b:=private.retention_upload_binding();v:=private.retention_upload_candidate(j.media_relation,j.media_asset_id);
 RETURN b IS NOT NULL AND b->>'policyId'=j.policy_id::text AND b->>'sha256'=j.policy_sha256
  AND coalesce(private.retention_ai_source_ready(),false) AND v IS NOT NULL AND v->>'sha256'=j.source_sha256
  AND v->'due'='true'::jsonb AND v->>'accountId'=j.account_id::text
  AND v->>'bucket'=a.bucket AND v->>'objectPath'=a.object_path AND private.retention_upload_blocker(v) IS NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_storage_delete_allowed(p_bucket text,p_path text,p_asset_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE j private.retention_jobs;a private.retention_storage_actions;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT j0.* INTO j FROM private.retention_storage_actions a0 JOIN private.retention_jobs j0 ON j0.id=a0.job_id
  WHERE j0.dataset='MEDIA_UPLOAD_UNFINISHED' AND a0.bucket=p_bucket AND a0.object_path=p_path AND a0.asset_id=p_asset_id
   AND a0.state='DISPATCHED' ORDER BY a0.created_at,a0.id LIMIT 1;
 IF NOT FOUND OR NOT private.retention_upload_lock(j.media_relation,j.media_asset_id) THEN RETURN false;END IF;
 SELECT * INTO j FROM private.retention_jobs WHERE id=j.id FOR UPDATE;
 SELECT * INTO a FROM private.retention_storage_actions WHERE job_id=j.id AND bucket=p_bucket AND object_path=p_path
  AND asset_id=p_asset_id AND state='DISPATCHED' FOR UPDATE;
 IF NOT FOUND THEN RETURN false;END IF;
 RETURN coalesce(private.retention_upload_storage_authorized(j,a),false);
END $function$;

-- Existing producer RPCs retain identity checks and return terminal FAILED receipts.

CREATE OR REPLACE FUNCTION private.media_asset_document(a private.owned_media_assets)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('assetId',v.id,'accountId',v.account_id,'scope',v.scope,'conversationId',v.conversation_id,'profileId',v.profile_id,
  'clientRequestId',v.client_request_id,'state',v.state,'selected',v.selected,'ref',case when v.state='READY' then v.storage_path else null end,
  'sha256',case when v.state='READY' then v.sanitized_sha256 else null end,'width',case when v.state='READY' then v.width else null end,
  'height',case when v.state='READY' then v.height else null end,'byteSize',case when v.state='READY' then v.byte_size else null end,
  'contentType','image/jpeg','authoritative',true)
 FROM jsonb_populate_record(NULL::private.owned_media_assets,private.retention_upload_project('private.owned_media_assets',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_document_v5(a private.agreement_photo_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',v.account_id,'agreementId',v.agreement_id,'agreementVersion',v.agreement_version,'clientRequestId',v.client_request_id,
 'assetId',v.id,'state',v.state,'attachedMessageId',v.attached_message_id,'photo',case when v.state='READY' then jsonb_build_object('assetId',v.id,'width',v.width,'height',v.height,'byteSize',v.byte_size,'contentType','image/jpeg') else null end,'authoritative',true)
 FROM jsonb_populate_record(NULL::private.agreement_photo_uploads_v5,private.retention_upload_project('private.agreement_photo_uploads_v5',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_document_v1(a private.agreement_voice_uploads_v1)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId', v.account_id, 'agreementId', v.agreement_id, 'agreementVersion', v.agreement_version, 'clientRequestId', v.client_request_id,
    'assetId', v.id, 'state', v.state, 'attachedMessageId', v.attached_message_id,
    'voice', case when v.state = 'READY' then jsonb_build_object('assetId', v.id, 'durationMs', v.duration_ms, 'byteSize', v.byte_size, 'contentType', 'audio/mp4') else null end,
    'authoritative', true)
 FROM jsonb_populate_record(NULL::private.agreement_voice_uploads_v1,private.retention_upload_project('private.agreement_voice_uploads_v1',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION private.group_media_document_v5(a private.group_media_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',v.account_id,'groupId',v.group_id,'clientRequestId',v.client_request_id,'assetId',v.id,
  'kind',v.kind,'state',v.state,'attachedMessageId',v.attached_message_id,'media',private.group_media_metadata_v5(v),'authoritative',true)
 FROM jsonb_populate_record(NULL::private.group_media_uploads_v5,private.retention_upload_project('private.group_media_uploads_v5',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_transfer_v5(a private.agreement_photo_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('receipt',private.agreement_photo_document_v5(v),'attemptId',v.attempt_id,'path',v.storage_path,'sha256',v.sanitized_sha256,
 'byteSize',v.byte_size,'dispatchState',v.dispatch_state,'dispatchOutcome',v.dispatch_outcome)
 FROM jsonb_populate_record(NULL::private.agreement_photo_uploads_v5,private.retention_upload_project('private.agreement_photo_uploads_v5',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_transfer_v1(a private.agreement_voice_uploads_v1)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('receipt', private.agreement_voice_document_v1(v), 'attemptId', v.attempt_id, 'path', v.storage_path, 'sha256', v.validated_sha256,
    'byteSize', v.byte_size, 'durationMs', v.duration_ms, 'dispatchState', v.dispatch_state, 'dispatchOutcome', v.dispatch_outcome)
 FROM jsonb_populate_record(NULL::private.agreement_voice_uploads_v1,private.retention_upload_project('private.agreement_voice_uploads_v1',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_media_upload_service(p_account_id uuid, p_scope text, p_target_id uuid, p_client_request_id uuid, p_input_sha256 text, p_input_bytes integer, p_input_type text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; c public.ai_conversations; refs text[]; avatar_marker text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_account_id is null or p_target_id is null or p_client_request_id is null or p_scope is null or p_scope not in('TASK','AVATAR')
  or p_input_sha256 is null or p_input_sha256!~'^[a-f0-9]{64}$' or p_input_bytes is null or p_input_bytes not between 1 and 10485760
  or p_input_type is null or p_input_type not in('image/jpeg','image/png','image/webp') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023'; end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('uskoci:media-upload:'||p_account_id::text||':'||p_client_request_id::text,130));
 if exists(select 1 from private.owned_media_assets x where x.account_id=p_account_id and x.client_request_id=p_client_request_id and x.state='CANCELLED') then raise exception 'MEDIA_COMMAND_CANCELLED' using errcode='55000'; end if;
 select * into a from private.owned_media_assets where account_id=p_account_id and client_request_id=p_client_request_id;
 if found then
  if a.scope is distinct from p_scope or coalesce(a.conversation_id,a.profile_id) is distinct from p_target_id or a.input_sha256 is distinct from p_input_sha256
   or a.input_bytes is distinct from p_input_bytes or a.input_type is distinct from p_input_type then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
  return jsonb_build_object('acquired',false,'attemptId',null,'asset',private.media_asset_document(a),'staged',case when a.state='STAGED' AND NOT private.retention_upload_retired('private.owned_media_assets',a.id) then
   jsonb_build_object('path',a.storage_path,'sha256',a.sanitized_sha256,'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome) else null end);
 end if;
 if p_scope='TASK' then
  c:=private.media_assert_task_edit(p_account_id,p_target_id); refs:=private.media_task_refs(c.id);
  if cardinality(refs)+(select count(*) from private.owned_media_assets where conversation_id=c.id and selected and state in('PROCESSING','STAGED')
   AND NOT private.retention_upload_retired('private.owned_media_assets',id))>=6
   then raise exception 'MEDIA_LIMIT_REACHED' using errcode='22023'; end if;
 else
  perform 1 from public.app_profiles where id=p_target_id and account_id=p_account_id and profile_status in('DRAFT','ACTIVE') for update;
  if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
  if exists(select 1 from private.owned_media_assets where profile_id=p_target_id and selected and state in('PROCESSING','STAGED')
   AND NOT private.retention_upload_retired('private.owned_media_assets',id))
   then raise exception 'MEDIA_UPLOAD_PENDING' using errcode='55000'; end if;
  select encode(extensions.digest((to_jsonb(p)-ARRAY['worker_dispatch_eligible_since','worker_dispatch_clock_source'])::text,'sha256'),'hex') into avatar_marker from public.app_profiles p where p.id=p_target_id;
 end if;
 insert into private.owned_media_assets(account_id,scope,conversation_id,profile_id,client_request_id,input_sha256,input_bytes,input_type,avatar_source_marker)
 values(p_account_id,p_scope,case when p_scope='TASK' then p_target_id end,case when p_scope='AVATAR' then p_target_id end,p_client_request_id,p_input_sha256,p_input_bytes,p_input_type,avatar_marker) returning * into a;
 return jsonb_build_object('acquired',true,'attemptId',a.attempt_id,'asset',private.media_asset_document(a),'staged',null);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_stage_media_upload_service(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid, p_sha256 text, p_width integer, p_height integer, p_byte_size integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; path text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id for update;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'MEDIA_ATTEMPT_STALE' using errcode='PT409'; end if;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;

 if p_sha256 is null or p_sha256!~'^[a-f0-9]{64}$' or p_width is null or p_width not between 1 and 1600 or p_height is null or p_height not between 1 and 1600
  or p_byte_size is null or p_byte_size not between 1 and 5242880 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023'; end if;
 path:=a.account_id::text||'/v5/'||a.id::text||'/'||p_sha256||'.jpg';
 if a.state in('STAGED','READY') then
  if a.storage_path is distinct from path or a.width is distinct from p_width or a.height is distinct from p_height or a.byte_size is distinct from p_byte_size
  then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
 elsif a.state='PROCESSING' then
  update private.owned_media_assets set state='STAGED',sanitized_sha256=p_sha256,storage_path=path,width=p_width,height=p_height,byte_size=p_byte_size where id=a.id;
 else raise exception 'MEDIA_NOT_EDITABLE' using errcode='55000'; end if;
 return jsonb_build_object('path',path,'sha256',p_sha256,'byteSize',p_byte_size);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_dispatch_media_upload_service(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id for update;
 if not found or p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'MEDIA_ATTEMPT_STALE' using errcode='PT409'; end if;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;

 if a.state<>'STAGED' or a.dispatch_state<>'NOT_DISPATCHED' then return false; end if;
 update private.owned_media_assets set dispatch_state='DISPATCHING' where id=a.id;
 return true;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_settle_media_upload_service(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text, p_outcome text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id for update;
 if not found or a.sanitized_sha256 is distinct from p_storage_sha256 or p_storage_sha256 is null
  or p_outcome is null or p_outcome not in('STORED','REJECTED') then raise exception 'MEDIA_STORAGE_UNCONFIRMED' using errcode='PT409'; end if;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;
 if a.dispatch_state='SETTLED' then
  if a.dispatch_outcome is distinct from p_outcome then raise exception 'MEDIA_STORAGE_UNCONFIRMED' using errcode='PT409'; end if;
  return true;
 end if;
 if a.dispatch_state<>'DISPATCHING' then raise exception 'MEDIA_STORAGE_UNCONFIRMED' using errcode='PT409'; end if;
 update private.owned_media_assets set dispatch_state='SETTLED',dispatch_outcome=p_outcome,
  selected=case when p_outcome='REJECTED' then false else selected end where id=a.id;
 return true;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_media_upload_service(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; c public.ai_conversations; refs text[];
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 -- Match conversation -> asset ordering with removal and final review.
 if a.scope='TASK' then select * into c from public.ai_conversations where id=a.conversation_id and account_id=p_account_id for update;
 else perform 1 from public.app_profiles where id=a.profile_id and account_id=p_account_id for update; end if;
 select * into a from private.owned_media_assets where id=p_asset_id for update;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;
 if a.state not in('STAGED','READY') or a.sanitized_sha256 is distinct from p_storage_sha256 or a.dispatch_state<>'SETTLED' or a.dispatch_outcome<>'STORED'
 then raise exception 'MEDIA_STORAGE_UNCONFIRMED' using errcode='PT409'; end if;
 if a.state='READY' then return private.media_asset_document(a); end if;
 update private.owned_media_assets set state='READY',selected=case when scope='TASK' and (c.id is null or c.status<>'OPEN') then false else selected end where id=a.id returning * into a;
 if a.scope='TASK' and a.selected then
  refs:=private.media_task_refs(c.id);
  if not(a.storage_path=any(refs)) then refs:=array_append(refs,a.storage_path); end if;
  perform private.media_write_task_refs(c,refs);
 end if;
 return private.media_asset_document(a);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_fail_media_upload_service(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id for update;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'MEDIA_ATTEMPT_STALE' using errcode='PT409'; end if;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN RETURN private.media_asset_document(a);END IF;
 if a.state='PROCESSING' then update private.owned_media_assets set state='FAILED',selected=false where id=a.id returning * into a; end if;
 return private.media_asset_document(a);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_cancel_media_upload(p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid := auth.uid(); c public.ai_conversations; a private.owned_media_assets; v_previous text;
begin
 if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if p_conversation_id is null or p_client_request_id is null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023'; end if;
 perform private.closure_assert_open(v_uid);
 -- Only the owner's own intake conversation may host the command. This is not an editability check: a draft
 -- that can no longer be edited may still retire an unconfirmed command identity.
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=v_uid;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 -- Same lock as the service claim: a delayed first send with this key waits here and then meets the tombstone.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:media-upload:'||v_uid::text||':'||p_client_request_id::text,130));
 -- RC02: preserve claim's advisory-first order, then lock conversation before asset.
 -- Re-read ownership under the lock; cancellation still does not require an editable draft.
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=v_uid for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 select * into a from private.owned_media_assets where account_id=v_uid and client_request_id=p_client_request_id for update;
 if not found then
  insert into private.owned_media_assets(account_id,scope,conversation_id,client_request_id,state,selected,dispatch_state)
  values(v_uid,'TASK',c.id,p_client_request_id,'CANCELLED',false,'NOT_DISPATCHED');
  return jsonb_build_object('accountId',v_uid,'conversationId',c.id,'clientRequestId',p_client_request_id,
   'previousState',null,'assetId',null,'selected',false,'cancelled',true,'authoritative',true);
 end if;
 if a.scope<>'TASK' or a.conversation_id is distinct from c.id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409'; end if;
 if a.state='CANCELLED' then
  return jsonb_build_object('accountId',v_uid,'conversationId',c.id,'clientRequestId',p_client_request_id,
   'previousState',null,'assetId',null,'selected',false,'cancelled',true,'authoritative',true);
 end if;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  RETURN jsonb_build_object('accountId',v_uid,'conversationId',a.conversation_id,'clientRequestId',a.client_request_id,
   'previousState','FAILED','assetId',a.id,'selected',false,'cancelled',true,'authoritative',true);
 END IF;
 v_previous := a.state;
 if a.state='READY' then
  -- An admitted photograph leaves the draft through the existing removal writer (refs plus selected=false);
  -- no Storage object is deleted here.
  perform public.rpc_remove_task_photo(a.conversation_id,a.id);
 elsif a.selected then
  -- PROCESSING/STAGED: the dispatch may still settle, but it can never select this photograph into the draft.
  -- FAILED is already retired.
  update private.owned_media_assets set selected=false where id=a.id;
 end if;
 select * into a from private.owned_media_assets where id=a.id;
 return jsonb_build_object('accountId',v_uid,'conversationId',a.conversation_id,'clientRequestId',a.client_request_id,
  'previousState',v_previous,'assetId',a.id,'selected',a.selected,'cancelled',true,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_discard_profile_avatar(p_asset_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=auth.uid() and scope='AVATAR';
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 perform 1 from public.app_profiles where id=a.profile_id and account_id=auth.uid() for update;
 select * into a from private.owned_media_assets where id=p_asset_id for update;
 if a.avatar_apply_receipt is not null then raise exception 'MEDIA_NOT_EDITABLE' using errcode='55000'; end if;
 IF NOT private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  update private.owned_media_assets set selected=false where id=a.id;
 END IF;
 return jsonb_build_object('assetId',a.id,'profileId',a.profile_id,'accountId',auth.uid(),'discarded',true,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_photo_upload_service_v5(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_photo_uploads_v5;ag public.agreements;v jsonb:=coalesce(p_input,'{}');acquired boolean:=false;items jsonb;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_agreement_id is null or jsonb_typeof(v)<>'object' or p_operation is null
 or p_operation not in('CLAIM','READ','CANCEL','LIST','STAGE','DISPATCH','SETTLE','FAIL') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation<>'SETTLE' and not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 if p_operation='LIST' then
  if v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  perform private.agreement_photo_context_v5(p_account_id,p_agreement_id,null,false);
  select coalesce(jsonb_agg(private.agreement_photo_document_v5(x) order by x.created_at desc),'[]') into items
  from(select * from private.agreement_photo_uploads_v5 where account_id=p_account_id and agreement_id=p_agreement_id and state not in('FAILED','CANCELLED') and attached_message_id is null
   AND NOT private.retention_upload_retired('private.agreement_photo_uploads_v5',id) order by created_at desc limit 120)x;
  return jsonb_build_object('accountId',p_account_id,'agreementId',p_agreement_id,'uploads',items,'authoritative',true);
 end if;
 if p_key is null or p_version is null or p_version<1 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation in('CLAIM','STAGE','DISPATCH') then
  ag:=private.agreement_photo_context_v5(p_account_id,p_agreement_id,p_version,true);
 elsif p_operation<>'SETTLE' then
  perform private.agreement_photo_context_v5(p_account_id,p_agreement_id,null,false);
 end if;
 perform pg_advisory_xact_lock(private.agreement_photo_key_v5(p_account_id));
 select * into a from private.agreement_photo_uploads_v5 where account_id=p_account_id and client_request_id=p_key for update;
 if found and(a.agreement_id<>p_agreement_id or a.agreement_version<>p_version) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in('READ','CANCEL','DISPATCH','FAIL') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 IF a.id IS NOT NULL AND private.retention_upload_retired('private.agreement_photo_uploads_v5',a.id)
 AND p_operation IN('STAGE','DISPATCH','SETTLE') THEN RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;
 if p_operation='READ' then
  if a.id is null then return jsonb_build_object('receipt',jsonb_build_object('accountId',p_account_id,'agreementId',p_agreement_id,'agreementVersion',p_version,'clientRequestId',p_key,
   'assetId',null,'state','ABSENT','attachedMessageId',null,'photo',null,'authoritative',true));end if;
 elsif p_operation='CANCEL' then
  if a.id is null then insert into private.agreement_photo_uploads_v5(account_id,agreement_id,agreement_version,client_request_id,state,cancelled_at)
   values(p_account_id,p_agreement_id,p_version,p_key,'CANCELLED',clock_timestamp()) returning * into a;
  elsif a.attached_message_id is null and a.state<>'CANCELLED' AND NOT private.retention_upload_retired('private.agreement_photo_uploads_v5',a.id) then update private.agreement_photo_uploads_v5 set state='CANCELLED',cancelled_at=clock_timestamp() where id=a.id returning * into a;end if;
 elsif p_operation='CLAIM' then
  if v-array['sha256','byteSize','contentType']<>'{}' or not(v?&array['sha256','byteSize','contentType'])
  or jsonb_typeof(v->'sha256')<>'string' or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$'
  or jsonb_typeof(v->'byteSize')<>'number' or(v->>'byteSize')!~'^[1-9][0-9]{0,7}$' or(v->>'byteSize')::integer>10485760
  or jsonb_typeof(v->'contentType')<>'string' or v->>'contentType' not in('image/jpeg','image/png','image/webp') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.id is not null then
   if a.state<>'CANCELLED' and(a.input_sha256<>v->>'sha256' or a.input_bytes<>(v->>'byteSize')::integer or a.input_type<>v->>'contentType') then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  else
   if(select count(*) from private.agreement_photo_uploads_v5 where account_id=p_account_id and admitted_at>clock_timestamp()-interval '24 hours')>=120
   or(select count(*) from private.agreement_photo_uploads_v5 where account_id=p_account_id and admitted_at>clock_timestamp()-interval '1 minute')>=12 then raise exception 'MEDIA_RATE_LIMITED' using errcode='54000';end if;
   insert into private.agreement_photo_uploads_v5(account_id,agreement_id,agreement_version,client_request_id,state,input_sha256,input_bytes,input_type,admitted_at)
   values(p_account_id,p_agreement_id,p_version,p_key,'PROCESSING',v->>'sha256',(v->>'byteSize')::integer,v->>'contentType',clock_timestamp()) returning * into a;acquired:=true;
  end if;
 elsif a.id is null then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';
 elsif p_operation='STAGE' then
  if v-array['attemptId','sha256','width','height','byteSize']<>'{}' or not(v?&array['attemptId','sha256','width','height','byteSize'])
  or jsonb_typeof(v->'attemptId')<>'string' or v->>'attemptId' is distinct from a.attempt_id::text
  or jsonb_typeof(v->'sha256')<>'string' or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$'
  or exists(select 1 from unnest(array['width','height','byteSize'])k where jsonb_typeof(v->k)<>'number' or(v->>k)!~'^[1-9][0-9]{0,7}$')
  or(v->>'width')::integer>1600 or(v->>'height')::integer>1600 or(v->>'byteSize')::integer>5242880 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.state='PROCESSING' then update private.agreement_photo_uploads_v5 set state='STAGED',sanitized_sha256=v->>'sha256',storage_path=p_account_id::text||'/agreement-v5/'||a.id::text||'/'||(v->>'sha256')||'.jpg',
   width=(v->>'width')::integer,height=(v->>'height')::integer,byte_size=(v->>'byteSize')::integer where id=a.id returning * into a;
  elsif a.state<>'CANCELLED' and(a.sanitized_sha256 is distinct from v->>'sha256' or a.width is distinct from(v->>'width')::integer or a.height is distinct from(v->>'height')::integer or a.byte_size is distinct from(v->>'byteSize')::integer) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 elsif p_operation='DISPATCH' then
  if a.state='STAGED' and a.dispatch_state='NOT_DISPATCHED' then update private.agreement_photo_uploads_v5 set dispatch_state='DISPATCHING' where id=a.id returning * into a;acquired:=true;end if;
 elsif p_operation='SETTLE' then
  if v-array['sha256','outcome']<>'{}' or not(v?&array['sha256','outcome']) or jsonb_typeof(v->'sha256')<>'string'
  or v->>'sha256' is distinct from a.sanitized_sha256 or v->>'outcome' not in('STORED','REJECTED') or jsonb_typeof(v->'outcome')<>'string'
  or a.dispatch_state='NOT_DISPATCHED' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.dispatch_state='SETTLED' and a.dispatch_outcome<>v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  update private.agreement_photo_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome=v->>'outcome',
   state=case when state='CANCELLED' then state when v->>'outcome'='STORED' then 'READY' else 'FAILED' end where id=a.id returning * into a;
 elsif p_operation='FAIL' then
  if a.state='PROCESSING' AND NOT private.retention_upload_retired('private.agreement_photo_uploads_v5',a.id) then update private.agreement_photo_uploads_v5 set state='FAILED' where id=a.id returning * into a;end if;
 end if;
 return private.agreement_photo_transfer_v5(a)||jsonb_build_object('acquired',acquired);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_voice_upload_service_v1(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_voice_uploads_v1; ag public.agreements; v jsonb := coalesce(p_input, '{}'); acquired boolean := false; items jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode = '42501'; end if;
  if p_account_id is null or p_agreement_id is null or jsonb_typeof(v) <> 'object' or p_operation is null
     or p_operation not in ('CLAIM','READ','CANCEL','LIST','STAGE','DISPATCH','SETTLE','FAIL') then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
  end if;
  if p_operation <> 'SETTLE' and not private.push_session_valid(p_account_id, p_session_id) then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_operation = 'LIST' then
    if v <> '{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
    perform private.agreement_voice_context_v1(p_account_id, p_agreement_id, null, false);
    select coalesce(jsonb_agg(private.agreement_voice_document_v1(x) order by x.created_at desc), '[]') into items
      from (select * from private.agreement_voice_uploads_v1 where account_id = p_account_id and agreement_id = p_agreement_id
              and state not in ('FAILED','CANCELLED') and attached_message_id is null
              AND NOT private.retention_upload_retired('private.agreement_voice_uploads_v1',id) order by created_at desc limit 20) x;
    return jsonb_build_object('accountId', p_account_id, 'agreementId', p_agreement_id, 'uploads', items, 'authoritative', true);
  end if;
  if p_key is null or p_version is null or p_version < 1 then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  if p_operation in ('CLAIM','STAGE','DISPATCH') then
    ag := private.agreement_voice_context_v1(p_account_id, p_agreement_id, p_version, true);
  elsif p_operation <> 'SETTLE' then
    perform private.agreement_voice_context_v1(p_account_id, p_agreement_id, null, false);
  end if;
  perform pg_advisory_xact_lock(private.agreement_voice_key_v1(p_account_id));
  select * into a from private.agreement_voice_uploads_v1 where account_id = p_account_id and client_request_id = p_key for update;
  if found and (a.agreement_id <> p_agreement_id or a.agreement_version <> p_version) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409'; end if;
  if p_operation in ('READ','CANCEL','DISPATCH') and v <> '{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  -- Dopuna 9 t.17: FAIL may carry the finite phase the server parser refused (never bytes, names or paths).
  if p_operation = 'FAIL' and v <> '{}' and (v - 'reason' <> '{}' or jsonb_typeof(v->'reason') <> 'string' or v->>'reason' not in ('VOICE_SIZE_INVALID','VOICE_CONTAINER_INVALID','VOICE_FORMAT_UNSUPPORTED','VOICE_DURATION_INVALID','VOICE_PARSER_EXCEPTION')) then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  IF a.id IS NOT NULL AND private.retention_upload_retired('private.agreement_voice_uploads_v1',a.id)
  AND p_operation IN('STAGE','DISPATCH','SETTLE') THEN RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;
  if p_operation = 'READ' then
    if a.id is null then
      return jsonb_build_object('receipt', jsonb_build_object('accountId', p_account_id, 'agreementId', p_agreement_id, 'agreementVersion', p_version, 'clientRequestId', p_key,
        'assetId', null, 'state', 'ABSENT', 'attachedMessageId', null, 'voice', null, 'authoritative', true));
    end if;
  elsif p_operation = 'CANCEL' then
    if a.id is null then
      insert into private.agreement_voice_uploads_v1(account_id, agreement_id, agreement_version, client_request_id, state, cancelled_at)
        values (p_account_id, p_agreement_id, p_version, p_key, 'CANCELLED', clock_timestamp()) returning * into a;
    elsif a.attached_message_id is null and a.state <> 'CANCELLED' AND NOT private.retention_upload_retired('private.agreement_voice_uploads_v1',a.id) then
      update private.agreement_voice_uploads_v1 set state = 'CANCELLED', cancelled_at = clock_timestamp() where id = a.id returning * into a;
    end if;
  elsif p_operation = 'CLAIM' then
    if v - array['sha256','byteSize','contentType'] <> '{}' or not (v ?& array['sha256','byteSize','contentType'])
       or jsonb_typeof(v->'sha256') <> 'string' or coalesce(v->>'sha256', '') !~ '^[a-f0-9]{64}$'
       or jsonb_typeof(v->'byteSize') <> 'number' or (v->>'byteSize') !~ '^[1-9][0-9]{0,7}$' or (v->>'byteSize')::integer > 4194304
       or jsonb_typeof(v->'contentType') <> 'string' or v->>'contentType' <> 'audio/mp4' then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.id is not null then
      if a.state <> 'CANCELLED' and (a.input_sha256 <> v->>'sha256' or a.input_bytes <> (v->>'byteSize')::integer or a.input_type <> v->>'contentType') then
        raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409';
      end if;
    else
      if (select count(*) from private.agreement_voice_uploads_v1 where account_id = p_account_id and admitted_at > clock_timestamp() - interval '24 hours') >= 60
         or (select count(*) from private.agreement_voice_uploads_v1 where account_id = p_account_id and admitted_at > clock_timestamp() - interval '1 minute') >= 6 then
        raise exception 'MEDIA_RATE_LIMITED' using errcode = '54000';
      end if;
      insert into private.agreement_voice_uploads_v1(account_id, agreement_id, agreement_version, client_request_id, state, input_sha256, input_bytes, input_type, admitted_at)
        values (p_account_id, p_agreement_id, p_version, p_key, 'PROCESSING', v->>'sha256', (v->>'byteSize')::integer, v->>'contentType', clock_timestamp()) returning * into a;
      acquired := true;
    end if;
  elsif a.id is null then raise exception 'MEDIA_NOT_FOUND' using errcode = '42501';
  elsif p_operation = 'STAGE' then
    -- No transformation is made in V1: the validated bytes ARE the input bytes, so the staged hash and size must equal the claimed ones.
    if v - array['attemptId','sha256','byteSize','durationMs'] <> '{}' or not (v ?& array['attemptId','sha256','byteSize','durationMs'])
       or jsonb_typeof(v->'attemptId') <> 'string' or v->>'attemptId' is distinct from a.attempt_id::text
       or jsonb_typeof(v->'sha256') <> 'string' or coalesce(v->>'sha256', '') !~ '^[a-f0-9]{64}$'
       or exists(select 1 from unnest(array['byteSize','durationMs']) k where jsonb_typeof(v->k) <> 'number' or (v->>k) !~ '^[1-9][0-9]{0,7}$')
       or (v->>'byteSize')::integer > 4194304 or (v->>'durationMs')::integer not between 300 and 300000
       or (a.input_sha256 is not null and (v->>'sha256' is distinct from a.input_sha256 or (v->>'byteSize')::integer is distinct from a.input_bytes)) then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.state = 'PROCESSING' then
      update private.agreement_voice_uploads_v1 set state = 'STAGED', validated_sha256 = v->>'sha256',
        storage_path = p_account_id::text || '/agreement-voice-v1/' || a.id::text || '/' || (v->>'sha256') || '.m4a',
        byte_size = (v->>'byteSize')::integer, duration_ms = (v->>'durationMs')::integer where id = a.id returning * into a;
    elsif a.state <> 'CANCELLED' and (a.validated_sha256 is distinct from v->>'sha256' or a.byte_size is distinct from (v->>'byteSize')::integer
        or a.duration_ms is distinct from (v->>'durationMs')::integer) then
      raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409';
    end if;
  elsif p_operation = 'DISPATCH' then
    if a.state = 'STAGED' and a.dispatch_state = 'NOT_DISPATCHED' then
      update private.agreement_voice_uploads_v1 set dispatch_state = 'DISPATCHING' where id = a.id returning * into a; acquired := true;
    end if;
  elsif p_operation = 'SETTLE' then
    if v - array['sha256','outcome'] <> '{}' or not (v ?& array['sha256','outcome']) or jsonb_typeof(v->'sha256') <> 'string'
       or v->>'sha256' is distinct from a.validated_sha256 or v->>'outcome' not in ('STORED','REJECTED') or jsonb_typeof(v->'outcome') <> 'string'
       or a.dispatch_state = 'NOT_DISPATCHED' then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.dispatch_state = 'SETTLED' and a.dispatch_outcome <> v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409'; end if;
    update private.agreement_voice_uploads_v1 set dispatch_state = 'SETTLED', dispatch_outcome = v->>'outcome',
      state = case when state = 'CANCELLED' then state when v->>'outcome' = 'STORED' then 'READY' else 'FAILED' end where id = a.id returning * into a;
  elsif p_operation = 'FAIL' then
    if a.state = 'PROCESSING' AND NOT private.retention_upload_retired('private.agreement_voice_uploads_v1',a.id) then update private.agreement_voice_uploads_v1 set state = 'FAILED', failure_reason = v->>'reason' where id = a.id returning * into a; end if;
  end if;
  return private.agreement_voice_transfer_v1(a) || jsonb_build_object('acquired', acquired);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_group_media_upload_service_v5(p_account_id uuid, p_session_id uuid, p_group_id uuid, p_client_request_id uuid, p_operation text, p_input jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare g private.group_conversations_v5;a private.group_media_uploads_v5;v jsonb:=coalesce(p_input,'{}');acquired boolean:=false;present boolean;media_kind text;path_part text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_group_id is null or jsonb_typeof(v)<>'object' or p_operation not in('LIST','CLAIM','READ','CANCEL','STAGE','DISPATCH','SETTLE','FAIL')
  or(p_operation<>'LIST' and p_client_request_id is null) then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation<>'SETTLE' and not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 -- Share the group lifecycle lock with sends, admission, cancellation and completion.
 select * into g from private.group_conversations_v5 where id=p_group_id for update;
 if not found or(p_operation<>'SETTLE' and not private.group_member_v5(g,p_account_id)) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 if p_operation in('CLAIM','STAGE','DISPATCH') then
  perform private.closure_assert_open(p_account_id,g.requester_account_id);
  if p_account_id<>g.requester_account_id then perform pg_advisory_xact_lock_shared(private.safety_pair_key(p_account_id,g.requester_account_id));end if;
  if not private.group_can_send_v5(g,p_account_id) then raise exception 'GROUP_READ_ONLY' using errcode='42501';end if;
 end if;
 if p_operation='LIST' then
  if v<>'{}' or p_client_request_id is not null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  return jsonb_build_object('accountId',p_account_id,'groupId',p_group_id,'uploads',(select coalesce(jsonb_agg(private.group_media_document_v5(x) order by x.admitted_at),'[]')
   from(select t.* from private.group_media_uploads_v5 t where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and state not in('FAILED','CANCELLED')
    AND NOT private.retention_upload_retired('private.group_media_uploads_v5',id) order by admitted_at desc limit 6)x),'authoritative',true);
 end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media:'||p_account_id::text||':'||p_client_request_id::text,137));
 select * into a from private.group_media_uploads_v5 where account_id=p_account_id and client_request_id=p_client_request_id for update;present:=found;
 if present and a.group_id<>p_group_id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in('READ','DISPATCH') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 IF present AND private.retention_upload_retired('private.group_media_uploads_v5',a.id)
 AND p_operation IN('STAGE','DISPATCH','SETTLE') THEN RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;
 -- The row lock is shared with the Storage INSERT guard. After its finite
 -- admission lease, a missing metadata row proves this exact path can no
 -- longer appear: every late INSERT is rejected by that same guard.
 if present AND NOT private.retention_upload_retired('private.group_media_uploads_v5',a.id)
 and p_operation in('READ','CANCEL','CLAIM') and a.dispatch_state='DISPATCHING'
  and a.dispatch_deadline<=clock_timestamp() and not exists(select 1 from storage.objects
   where bucket_id=case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=a.storage_path) then
  update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome='REJECTED',
   state=case when state='CANCELLED' then state else 'FAILED' end where id=a.id returning * into a;
 end if;
 -- Edge has a 50-second absolute budget. A CLAIM with no STAGE/path after
 -- 60 seconds cannot still produce an admitted Storage object. The row lock
 -- fences a late STAGE and frees the active-upload slot on READ or retry.
 if present AND NOT private.retention_upload_retired('private.group_media_uploads_v5',a.id)
 and a.state='PROCESSING' and a.admitted_at<=clock_timestamp()-interval '60 seconds'
  and p_operation in('READ','CLAIM','CANCEL','STAGE') then
  update private.group_media_uploads_v5 set state='FAILED' where id=a.id returning * into a;
  -- Return a terminal receipt instead of raising: an exception would roll
  -- back the FAILED transition and leave the original command stuck.
  if p_operation='STAGE' then
   return jsonb_build_object('receipt',private.group_media_document_v5(a),'attemptId',a.attempt_id,'path',a.storage_path,'sha256',a.sanitized_sha256,
    'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome,'acquired',false);
  end if;
 end if;

 if p_operation='READ' and not present then
  return jsonb_build_object('receipt',jsonb_build_object('accountId',p_account_id,'groupId',p_group_id,'clientRequestId',p_client_request_id,
   'assetId',null,'kind',null,'state','ABSENT','attachedMessageId',null,'media',null,'authoritative',true),
   'attemptId',null,'path',null,'sha256',null,'byteSize',null,'dispatchState','NOT_DISPATCHED','dispatchOutcome',null,'acquired',false);
 elsif p_operation='CANCEL' then
  if v-array['kind']<>'{}' or coalesce(v->>'kind','') not in('PHOTO','VOICE') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if present and a.kind<>v->>'kind' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  if not present then
   insert into private.group_media_uploads_v5(group_id,account_id,client_request_id,kind,state,input_sha256,input_bytes,input_type,cancelled_at)
    values(p_group_id,p_account_id,p_client_request_id,v->>'kind','CANCELLED',repeat('0',64),1,case v->>'kind' when 'PHOTO' then 'image/jpeg' else 'audio/mp4' end,clock_timestamp()) returning * into a;
  elsif a.attached_message_id is null and a.state<>'CANCELLED' AND NOT private.retention_upload_retired('private.group_media_uploads_v5',a.id) then
   update private.group_media_uploads_v5 set state='CANCELLED',cancelled_at=clock_timestamp() where id=a.id returning * into a;
  end if;
 elsif p_operation='CLAIM' then
  media_kind:=v->>'kind';
  if v-array['kind','sha256','byteSize','contentType']<>'{}' or not(v?&array['kind','sha256','byteSize','contentType'])
   or jsonb_typeof(v->'byteSize')<>'number' or coalesce(media_kind,'') not in('PHOTO','VOICE') or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$' or coalesce(v->>'byteSize','')!~'^[1-9][0-9]{0,7}$'
   or(v->>'byteSize')::integer>(case media_kind when 'VOICE' then 4194304 else 10485760 end)
   or not((media_kind='PHOTO' and v->>'contentType' in('image/jpeg','image/png','image/webp'))or(media_kind='VOICE' and v->>'contentType'='audio/mp4'))
   then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if present then
   if a.kind<>media_kind or(a.state<>'CANCELLED' and(a.input_sha256<>v->>'sha256' or a.input_bytes<>(v->>'byteSize')::integer or a.input_type<>v->>'contentType')) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  else
   perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media-admission:'||p_account_id::text,137));
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and kind=media_kind and admitted_at>clock_timestamp()-interval '24 hours')>=(case media_kind when 'PHOTO' then 120 else 60 end)
    or(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and kind=media_kind and admitted_at>clock_timestamp()-interval '1 minute')>=(case media_kind when 'PHOTO' then 12 else 6 end) then raise exception 'MEDIA_RATE_LIMITED' using errcode='54000';end if;
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and state not in('FAILED','CANCELLED')
    AND NOT private.retention_upload_retired('private.group_media_uploads_v5',id))>=6 then raise exception 'MEDIA_LIMIT_REACHED' using errcode='55000';end if;
   insert into private.group_media_uploads_v5(group_id,account_id,client_request_id,kind,input_sha256,input_bytes,input_type)
    values(p_group_id,p_account_id,p_client_request_id,media_kind,v->>'sha256',(v->>'byteSize')::integer,v->>'contentType') returning * into a;acquired:=true;
  end if;
 elsif not present then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';
 elsif p_operation='STAGE' then
  if v->>'attemptId' is distinct from a.attempt_id::text or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$'
   or jsonb_typeof(v->'byteSize')<>'number' or coalesce(v->>'byteSize','')!~'^[1-9][0-9]{0,7}$' or(v->>'byteSize')::integer>5242880 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.kind='PHOTO' then
   if v-array['attemptId','sha256','width','height','byteSize']<>'{}' or not(v?&array['attemptId','sha256','width','height','byteSize'])
    or exists(select 1 from unnest(array['width','height'])k where jsonb_typeof(v->k)<>'number' or coalesce(v->>k,'')!~'^[1-9][0-9]{0,3}$' or(v->>k)::integer>1600) then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  else
   if v-array['attemptId','sha256','durationMs','byteSize']<>'{}' or not(v?&array['attemptId','sha256','durationMs','byteSize'])
    or jsonb_typeof(v->'durationMs')<>'number' or coalesce(v->>'durationMs','')!~'^[1-9][0-9]{0,5}$' or(v->>'durationMs')::integer not between 300 and 300000 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  end if;
  path_part:=case a.kind when 'PHOTO' then 'group-photo-v5/' else 'group-voice-v5/' end;
  if a.state='PROCESSING' then
   update private.group_media_uploads_v5 set state='STAGED',sanitized_sha256=v->>'sha256',storage_path=p_account_id::text||'/'||path_part||a.id::text||'/'||(v->>'sha256')||case a.kind when 'PHOTO' then '.jpg' else '.m4a' end,
    width=(v->>'width')::integer,height=(v->>'height')::integer,duration_ms=(v->>'durationMs')::integer,byte_size=(v->>'byteSize')::integer where id=a.id returning * into a;
  elsif a.state<>'CANCELLED' and(a.sanitized_sha256 is distinct from v->>'sha256' or a.width is distinct from(v->>'width')::integer or a.height is distinct from(v->>'height')::integer
   or a.duration_ms is distinct from(v->>'durationMs')::integer or a.byte_size is distinct from(v->>'byteSize')::integer) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 elsif p_operation='DISPATCH' then
  if a.state='STAGED' and a.dispatch_state='NOT_DISPATCHED' then update private.group_media_uploads_v5 set dispatch_state='DISPATCHING',dispatch_deadline=clock_timestamp()+interval '60 seconds' where id=a.id returning * into a;acquired:=true;end if;
 elsif p_operation='SETTLE' then
  if v-array['sha256','outcome']<>'{}' or not(v?&array['sha256','outcome']) or v->>'sha256' is distinct from a.sanitized_sha256 or coalesce(v->>'outcome','') not in('STORED','REJECTED') or a.dispatch_state='NOT_DISPATCHED' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.dispatch_state='SETTLED' and a.dispatch_outcome<>v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome=v->>'outcome',state=case when state='CANCELLED' then state when v->>'outcome'='STORED' then 'READY' else 'FAILED' end where id=a.id returning * into a;
 elsif p_operation='FAIL' then
  if v-array['reason']<>'{}' or coalesce(v->>'reason','') not in('VOICE_SIZE_INVALID','VOICE_CONTAINER_INVALID','VOICE_FORMAT_UNSUPPORTED','VOICE_DURATION_INVALID','VOICE_PARSER_EXCEPTION','MEDIA_SANITIZATION_FAILED') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.state='PROCESSING' AND NOT private.retention_upload_retired('private.group_media_uploads_v5',a.id) then update private.group_media_uploads_v5 set state='FAILED',failure_reason=v->>'reason' where id=a.id returning * into a;end if;
 end if;
 a:=jsonb_populate_record(NULL::private.group_media_uploads_v5,
  private.retention_upload_project('private.group_media_uploads_v5',to_jsonb(a)));
 return jsonb_build_object('receipt',private.group_media_document_v5(a),'attemptId',a.attempt_id,'path',a.storage_path,'sha256',a.sanitized_sha256,
  'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome,'acquired',acquired);
end $function$;

-- Same retention/Storage owners, exact authorization, and fail-closed source admission.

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
 if m-ARRAY['needTerminal','legalConsent','agreementMessages','unfinishedUpload']-ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256']<>'{}'::jsonb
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

CREATE OR REPLACE FUNCTION private.retention_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE i integer;j jsonb;r jsonb;consent jsonb;agreements jsonb;uploads jsonb;deleted integer:=0;needs integer:=0;deferred integer:=0;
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
 uploads:=private.retention_upload_maintenance(p_batch);
 RETURN jsonb_build_object('deletedConversations',deleted,'deletedNeeds',needs,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code','storageCleanup','TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA','legalConsent',consent,'agreementMessages',agreements,'unfinishedUploads',uploads);
END $function$;

CREATE OR REPLACE FUNCTION private.execute_retention_job(p_job_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare j private.retention_jobs;b jsonb;v jsonb;now_at timestamptz;code text;v_result jsonb;message_count integer:=0;account uuid;
begin
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=p_job_id AND dataset='MEDIA_UPLOAD_UNFINISHED') THEN
  RETURN private.execute_upload_retention_job(p_job_id,p_attempt_id);
 END IF;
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

CREATE OR REPLACE FUNCTION private.retention_storage_authorized(j private.retention_jobs, a private.retention_storage_actions)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;v jsonb;m private.owned_media_assets;
BEGIN
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN RETURN private.retention_upload_storage_authorized(j,a);END IF;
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
  WHERE object_path=p_path AND first_dispatched_at IS NOT NULL)
 OR EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
  AND source_scope->>'objectPath'=p_path);
$function$;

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
        or ((private.retention_need_binding() is not null or private.retention_agreement_binding() is not null or private.retention_upload_binding() is not null) and coalesce(private.retention_ai_source_ready(),false)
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

CREATE OR REPLACE FUNCTION private.closure_blockers_v5(a uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare codes text[]:='{}';
begin
 if exists(select 1 from private.retention_holds where account_id=a and active) then codes:=array_append(codes,'RETENTION_HOLD');end if;
 if exists(select 1 from public.agreements where (requester_account_id=a or worker_account_id=a) and status not in('COMPLETED','CANCELLED')) then codes:=array_append(codes,'ACTIVE_AGREEMENT');end if;
 if exists(select 1 from public.needs where requester_account_id=a and status in('PUBLISHED','SELECTION','ACTIVE')) then codes:=array_append(codes,'OPEN_TASK');end if;
 if exists(select 1 from public.marketplace_responses where worker_account_id=a and status in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')) then codes:=array_append(codes,'ACTIVE_APPLICATION');end if;
 if exists(select 1 from private.ai_need_turn_commands where account_id=a and state='PROCESSING')
 or exists(select 1 from private.worker_ai_turns where account_id=a and state='PROCESSING')
 or exists(select 1 from private.ai_task_review_pre_evaluations where account_id=a and state='EVALUATING' and lease_expires_at>statement_timestamp())
 or exists(select 1 from private.qa_ai_commands where account_id=a and state='PROCESSING')
 or exists(select 1 from private.retention_jobs where account_id=a and(status='CLAIMED'
  or(dataset='MEDIA_UPLOAD_UNFINISHED' and status<>'SUCCEEDED')))
 -- A committed retirement keeps the same owner through physical absence and
 -- fixed-row minimization. Closure must not orphan a WAITING Storage action.
 or exists(select 1 from public.data_export_requests where account_id=a and status='PROCESSING') then codes:=array_append(codes,'PENDING_WORKFLOW');end if;
 if exists(select 1 from private.owned_media_assets where account_id=a and dispatch_state='DISPATCHING')
 -- WI-12 / F-329: an unverified export artifact is settled once its producer lease is over, no cleanup is in flight and
 -- cleanup confirmed the object deleted. Before, such an artifact blocked closure forever. A late upload of that exact path
 -- still lands in data-export-artifacts under the owner prefix and is removed by the closure storage inventory.
 or exists(select 1 from private.data_export_artifacts where account_id=a and verified_at is null
  and not (deleted_at is not null and cleanup_deleted is true and cleanup_lease_until is null and lease_until<=statement_timestamp()))
  then codes:=array_append(codes,'STORAGE_PRODUCER_UNSETTLED');end if;
 -- A foreign bucket or a legacy object without an authoritative owner-prefix
 -- cannot become an arbitrary service-role deletion target.
 if exists(select 1 from storage.objects where (owner_id=a::text or split_part(name,'/',1)=a::text)
 and (bucket_id not in('profile-media','data-export-artifacts','agreement-voice') or split_part(name,'/',1)<>a::text or name~'(^|/)[.][.](/|$)' or strpos(name,chr(92))>0)) then codes:=array_append(codes,'STORAGE_INVENTORY_UNSUPPORTED');end if;
 if private.media_owner_protected_v5(a) then codes:=array_append(codes,'MEDIA_EVIDENCE_POLICY_NOT_READY');end if;
 if exists(select 1 from private.support_cases_v5 where account_id=a) then codes:=array_append(codes,'SUPPORT_RETENTION_POLICY_NOT_READY');end if;
 if exists(select 1 from private.agreement_photo_uploads_v5 where account_id=a and dispatch_state='DISPATCHING')
 or exists(select 1 from private.agreement_voice_uploads_v1 where account_id=a and dispatch_state='DISPATCHING')
 or exists(select 1 from private.group_media_uploads_v5 where account_id=a and dispatch_state='DISPATCHING' and dispatch_deadline>statement_timestamp()) then codes:=array_append(codes,'MEDIA_UPLOAD_PENDING');end if;
 return codes;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_asset_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 -- One exact periodic row certificate, minted by the fixed-patch private
 -- executor in this same backend/transaction. Caller roles or GUCs are not authority.
 IF TG_OP IN('UPDATE','DELETE') AND(private.retention_agreement_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END)
  OR private.retention_upload_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END)) THEN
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
 IF TG_OP IN('UPDATE','DELETE') AND(private.retention_agreement_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END)
  OR private.retention_upload_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END)) THEN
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
 IF private.retention_agreement_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id)
 OR private.retention_upload_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id) THEN RETURN OLD;END IF;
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
  IF private.retention_agreement_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id)
 OR private.retention_upload_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id) THEN RETURN OLD;END IF;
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
 IF private.retention_agreement_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id)
 OR private.retention_upload_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id) THEN RETURN OLD;END IF;
 perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
 select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation=x.generation and c.account_id=x.account_id
 where x.account_id=a.account_id and x.state='EXECUTING' and c.kind='STORAGE_DELETE' and c.state='DISPATCHED' and c.bucket=b and c.object_path=p;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 perform private.closure_assert_current_v5(e);
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
 if private.closure_erasure_media_protected_v5(a.account_id,p) then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return old;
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
 IF private.retention_need_binding() IS NULL AND private.retention_agreement_binding() IS NULL AND private.retention_upload_binding() IS NULL THEN RETURN jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');END IF;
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
  IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
   IF NOT private.retention_upload_lock(j.media_relation,j.media_asset_id) THEN CONTINUE;END IF;
  ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
   IF NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN CONTINUE;END IF;
  ELSE
   PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN CONTINUE;END IF;
  END IF;
  IF NOT pg_try_advisory_xact_lock(private.media_evidence_key_v5(j.account_id)) THEN CONTINUE;END IF;
  SELECT * INTO a FROM private.retention_storage_actions WHERE id=candidate.id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR a.state='VERIFIED' THEN CONTINUE;END IF;
  IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
   IF a.asset_id IS DISTINCT FROM j.media_asset_id OR private.retention_upload_document(j.media_relation,j.media_asset_id) IS NULL THEN CONTINUE;END IF;
  ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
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
 -- A verified action remains an immutable receipt after its upload row has
 -- been minimized. Replaying it creates no new dispatch or mutation authority.
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' AND j.status='SUCCEEDED' THEN
  SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
  IF NOT FOUND OR a.account_id IS DISTINCT FROM j.account_id OR a.attempt_id IS DISTINCT FROM p_attempt_id
  THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
  IF a.state<>'VERIFIED' THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
  RETURN jsonb_build_object('admitted',false,'action',private.retention_storage_document(a,j));
 END IF;
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
  IF NOT private.retention_upload_lock(j.media_relation,j.media_asset_id) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
  IF NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSE PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE;END IF;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
 IF NOT FOUND OR a.attempt_id IS DISTINCT FROM p_attempt_id OR a.account_id IS DISTINCT FROM j.account_id
 THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF a.state='VERIFIED' THEN RETURN jsonb_build_object('admitted',false,'action',private.retention_storage_document(a,j));END IF;
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
  IF a.asset_id IS DISTINCT FROM j.media_asset_id OR private.retention_upload_document(j.media_relation,j.media_asset_id) IS NULL THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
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
 -- A verified action remains an immutable receipt after its upload row has
 -- been minimized. Replaying it creates no new dispatch or mutation authority.
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' AND j.status='SUCCEEDED' THEN
  SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
  IF NOT FOUND OR a.account_id IS DISTINCT FROM j.account_id OR a.attempt_id IS DISTINCT FROM p_attempt_id
  THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
  IF a.state<>'VERIFIED' THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
  RETURN private.retention_storage_document(a,j)||jsonb_build_object('evidence',p_evidence);
 END IF;
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
  IF NOT private.retention_upload_lock(j.media_relation,j.media_asset_id) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
  IF NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSE PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE;END IF;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
 IF NOT FOUND OR a.attempt_id IS DISTINCT FROM p_attempt_id OR a.account_id IS DISTINCT FROM j.account_id
 THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF a.state='PENDING' THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_DISPATCHED' USING ERRCODE='PT409';END IF;
 IF a.state='VERIFIED' THEN RETURN private.retention_storage_document(a,j)||jsonb_build_object('evidence',p_evidence);END IF;
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
  IF a.asset_id IS DISTINCT FROM j.media_asset_id OR private.retention_upload_document(j.media_relation,j.media_asset_id) IS NULL THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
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

CREATE OR REPLACE FUNCTION public.rpc_get_retention_execution_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;n jsonb;l jsonb;g jsonb;u jsonb;s boolean;unsupported jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000';END IF;
 b:=private.retention_execution_binding();n:=private.retention_need_binding();l:=private.retention_legal_consent_binding();g:=private.retention_agreement_binding();u:=private.retention_upload_binding();s:=coalesce(private.retention_ai_source_ready(),false);
 SELECT coalesce(jsonb_agg(code ORDER BY code),'[]'::jsonb) INTO unsupported FROM private.retention_data_classes
  WHERE active AND code NOT IN('AI_VOLATILE','NEED_PUBLIC','LEGAL_CONSENT','AGREEMENT_MESSAGES','MEDIA_OBJECTS');
 RETURN jsonb_build_object('engineVersion','R10_RETENTION_V5','executionAdmitted',s AND (b IS NOT NULL OR n IS NOT NULL OR l IS NOT NULL OR g IS NOT NULL OR u IS NOT NULL),
  'policyVersion',b->>'policyVersion','datasets',jsonb_build_array(
   jsonb_build_object('dataset','AI_ABANDONED_UNBOUND','dataClass','AI_VOLATILE','action','DELETE','ready',s AND b IS NOT NULL,
    'reason',CASE WHEN b IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','NEED_TERMINAL_UNAGREED','dataClass','NEED_PUBLIC','action','DELETE','ready',s AND n IS NOT NULL,
    'reason',CASE WHEN n IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','LEGAL_CONSENT_CLOSED','dataClass','LEGAL_CONSENT','action','DELETE','ready',s AND l IS NOT NULL,
    'reason',CASE WHEN l IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','AGREEMENT_MESSAGES','dataClass','AGREEMENT_MESSAGES','action','REDACT_CONTENT_AND_DELETE_MEDIA',
    'scope','PROVEN_COMPLETED_ONLY','calendarYears',1,'calendarZone','UTC','ready',s AND g IS NOT NULL,
    'reason',CASE WHEN g IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','MEDIA_UPLOAD_UNFINISHED','dataClass','MEDIA_OBJECTS','action','DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT',
    'scope','PROCESSING_STAGED_ONLY','retentionSeconds',86400,'ready',s AND u IS NOT NULL,
    'reason',CASE WHEN u IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END)),
  'unsupportedDataClasses',unsupported,'storageCleanup','TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA');
END $function$;

CREATE OR REPLACE FUNCTION private.closure_source_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(private.closure_schema_digest_v5_139()||':'||private.closure_erasure_program_digest_v5()||':'||private.agreement_invalidation_surface_v1()||':'||private.agreement_voice_surface_v1()||':'||string_agg(signature||':'||md5(p.prosrc),E'\n' order by signature),'UTF8'),'sha256'),'hex')
 from unnest(array['private.retention_upload_binding()','private.retention_upload_document(text,uuid)','private.retention_upload_candidate(text,uuid)','private.retention_upload_blocker(jsonb)','private.retention_upload_lock(text,uuid)','private.retention_upload_retired(text,uuid)','private.retention_upload_project(text,jsonb)','private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_upload_row_fence()','private.retention_upload_apply_row(uuid)','private.claim_upload_retention_job(uuid)','private.execute_upload_retention_job(uuid,uuid)','private.retention_upload_maintenance(integer)','private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_upload_storage_delete_allowed(text,text,uuid)','private.media_asset_document(private.owned_media_assets)','public.rpc_claim_media_upload_service(uuid,text,uuid,uuid,text,integer,text)','public.rpc_stage_media_upload_service(uuid,uuid,uuid,text,integer,integer,integer)','public.rpc_dispatch_media_upload_service(uuid,uuid,uuid)','public.rpc_settle_media_upload_service(uuid,uuid,text,text)','public.rpc_complete_media_upload_service(uuid,uuid,text)','public.rpc_fail_media_upload_service(uuid,uuid,uuid)','public.rpc_cancel_media_upload(uuid,uuid)','public.rpc_discard_profile_avatar(uuid)','private.agreement_execution_cancelled_clock_v1()','private.agreement_cancellation_facts_v1(uuid)','private.retention_agreement_binding()','private.retention_agreement_candidate(uuid,uuid,uuid)','private.retention_agreement_lock(uuid,uuid,uuid)','private.retention_agreement_held(jsonb)','private.retention_agreement_assets(private.retention_jobs)','private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean)','private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_agreement_apply_row(uuid,regclass,uuid)','private.claim_agreement_retention_job(uuid)','private.execute_agreement_retention_job(uuid,uuid)','private.retention_agreement_maintenance(integer)','private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_delete_allowed(text,text,uuid)','private.ai_task_review_immutable()','private.claim_need_retention_job(uuid)','private.claim_retention_job(uuid)','private.dispatch_match_fact_capture_v1()','private.edge_worker_tick_v5(timestamp with time zone)','private.execute_need_retention_job(uuid,uuid)','private.execute_retention_job(uuid,uuid)','private.guard_ai_fact_schema()','private.guard_ai_fact_write()','private.guard_media_evidence_asset_v5()','private.guard_need_edit_base_marker()','private.guard_need_write()','private.guard_profile_write()','private.guard_remaining_search_close_fields()','private.guard_retention_ai_origin()','private.reject_need_publication_decision_mutation()','private.retention_assert_media_path_available(text)','private.retention_execution_binding()','private.retention_legal_consent_binding()','private.retention_legal_consent_maintenance(integer)','public.rpc_accept_legal_bundle(text)','public.rpc_accept_reviewed_legal_bundle(text,text,text)','private.closure_assert_open(uuid,uuid)','private.closure_account_key(uuid)','private.closure_account_restricted(uuid)','private.retention_maintenance(integer)','private.retention_need_account_held(uuid)','private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)','private.retention_need_binding()','private.retention_need_candidate(uuid,timestamp with time zone)','private.retention_need_conversation_held(uuid,uuid)','private.retention_need_conversations(uuid)','private.retention_need_ids(jsonb,text)','private.retention_need_media_exclusive(uuid,uuid)','private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_need_patch(text,jsonb,text)','private.retention_need_relations()','private.retention_need_row_blocker(private.retention_jobs,text,jsonb)','private.retention_need_scope(text)','private.retention_need_scope_snapshot(uuid,jsonb)','private.retention_need_terminal_clock()','private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)','private.retention_storage_path_retired(text)','private.retention_storage_write_fence()','private.set_updated_at()','public.rpc_ai_need_review_v2(uuid)','public.rpc_claim_retention_storage_action_service()','public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)','public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)','public.rpc_get_ai_confirmed_pin_state(uuid)','public.rpc_get_need_location_review(uuid)','public.rpc_get_retention_execution_status()','public.rpc_read_task(uuid)','public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)','rls_private.retention_need_source_visible(uuid)','private.data_export_descriptor(uuid,uuid)','private.data_export_lock(uuid,uuid,boolean)','private.data_export_maintenance(integer)','private.data_export_part_document(private.data_export_artifacts)','private.revoke_data_export_receipt(uuid,uuid)','public.rpc_authorize_data_export_download(uuid,uuid)','public.rpc_claim_data_export(uuid,uuid)','public.rpc_claim_data_export_cleanup(uuid,uuid)','public.rpc_complete_data_export(uuid,uuid,bigint,text)','public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)','public.rpc_confirm_data_export_download(uuid,uuid)','public.rpc_fail_data_export(uuid,uuid,text,boolean)','public.rpc_get_data_export_status()','public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)','public.rpc_renew_data_export_lease(uuid,uuid)','public.rpc_request_data_export(text)','public.rpc_resolve_data_export_download(uuid,uuid,uuid)','private.capture_agreement_media_v5(uuid,integer,boolean)','private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)',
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
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=277
$function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array['private.retention_upload_binding()','private.retention_upload_document(text,uuid)','private.retention_upload_candidate(text,uuid)','private.retention_upload_blocker(jsonb)','private.retention_upload_lock(text,uuid)','private.retention_upload_retired(text,uuid)','private.retention_upload_project(text,jsonb)','private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_upload_row_fence()','private.retention_upload_apply_row(uuid)','private.claim_upload_retention_job(uuid)','private.execute_upload_retention_job(uuid,uuid)','private.retention_upload_maintenance(integer)','private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_upload_storage_delete_allowed(text,text,uuid)','private.agreement_photo_asset_guard_v5()','private.agreement_voice_asset_guard_v1()','private.agreement_photo_storage_guard_v5()','private.media_asset_document(private.owned_media_assets)','private.agreement_photo_document_v5(private.agreement_photo_uploads_v5)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','public.rpc_claim_media_upload_service(uuid,text,uuid,uuid,text,integer,text)','public.rpc_stage_media_upload_service(uuid,uuid,uuid,text,integer,integer,integer)','public.rpc_dispatch_media_upload_service(uuid,uuid,uuid)','public.rpc_settle_media_upload_service(uuid,uuid,text,text)','public.rpc_complete_media_upload_service(uuid,uuid,text)','public.rpc_fail_media_upload_service(uuid,uuid,uuid)','public.rpc_cancel_media_upload(uuid,uuid)','public.rpc_discard_profile_avatar(uuid)','public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','private.agreement_execution_cancelled_clock_v1()','private.agreement_cancellation_facts_v1(uuid)','private.retention_agreement_binding()','private.retention_agreement_candidate(uuid,uuid,uuid)','private.retention_agreement_lock(uuid,uuid,uuid)','private.retention_agreement_held(jsonb)','private.retention_agreement_assets(private.retention_jobs)','private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean)','private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_agreement_apply_row(uuid,regclass,uuid)','private.claim_agreement_retention_job(uuid)','private.execute_agreement_retention_job(uuid,uuid)','private.retention_agreement_maintenance(integer)','private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_delete_allowed(text,text,uuid)',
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

CREATE OR REPLACE FUNCTION private.retention_need_row_blocker(j private.retention_jobs, r text, t jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE cid uuid; own uuid; peer uuid; rid uuid; path text; child text; more boolean;
BEGIN
 IF private.retention_need_account_held(j.account_id) THEN RETURN 'HELD';END IF;
 own:=nullif(coalesce(t->>'account_id',t->>'worker_account_id',t->>'asker_account_id',
  t->>'answered_by_account_id',t->>'actor_account_id',t->>'recipient_user_id',t->>'owner_account_id'),'')::uuid;
 -- These children carry only their immutable parent key. Their parent's
 -- account hold/closure fence protects the same personal copy, not all rows
 -- of this task. A missing parent is not permission to erase an unknown owner.
 IF r='public.notification_push_attempts' THEN
  SELECT recipient_user_id INTO own FROM public.notification_deliveries WHERE id=(t->>'delivery_id')::uuid;
  IF NOT FOUND THEN RETURN 'SHARED_REFERENCE';END IF;
 ELSIF r='public.marketplace_response_versions' THEN
  SELECT worker_account_id INTO own FROM public.marketplace_responses WHERE id=(t->>'response_id')::uuid;
  IF NOT FOUND THEN RETURN 'SHARED_REFERENCE';END IF;
 END IF;
 peer:=CASE WHEN r='private.dispatch_match_facts_v1' THEN nullif(t->>'peer_account_id','')::uuid END;
 FOREACH own IN ARRAY array_remove(ARRAY[own,peer],NULL::uuid) LOOP
  IF private.retention_need_account_held(own) THEN RETURN 'HELD';END IF;
  IF private.closure_account_restricted(own) THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 END LOOP;
 IF r='private.dispatch_match_facts_v1' AND t->>'source_kind'='7' THEN
  -- A tombstone has no payload. Keep the exact review/conversation mapping
  -- captured before parent cleanup so a later scoped hold still owns its key.
  FOR cid IN SELECT DISTINCT (value->>'conversationId')::uuid
   FROM jsonb_array_elements(coalesce(j.source_scope->'batchReferences','[]'::jsonb))
   WHERE value->>'key'=t->>'entity_key' LOOP
   IF private.retention_need_conversation_held(j.account_id,cid) THEN RETURN 'HELD';END IF;
   IF EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=cid)
    AND NOT EXISTS(SELECT 1 FROM private.retention_need_conversations(j.need_id) c WHERE c.id=cid AND c.exclusive)
   THEN RETURN 'SHARED_REFERENCE';END IF;
  END LOOP;
 END IF;
 cid:=CASE WHEN r='public.ai_conversations' THEN (t->>'id')::uuid ELSE nullif(t->>'conversation_id','')::uuid END;
 IF r IN('private.ai_task_review_commands','private.ai_task_review_pre_evaluations') THEN
  SELECT conversation_id INTO cid FROM private.ai_task_reviews WHERE id=(t->>'review_id')::uuid;
 END IF;
 IF r IN('private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_need_bindings_v1') THEN
  SELECT conversation_id INTO cid FROM private.ai_task_reviews WHERE id=(t->>'source_review_id')::uuid;
 END IF;
 IF cid IS NOT NULL THEN
  IF NOT EXISTS(SELECT 1 FROM private.retention_need_conversations(j.need_id) c WHERE c.id=cid AND c.exclusive)
   THEN RETURN 'SHARED_REFERENCE';END IF;
  IF private.retention_need_conversation_held(j.account_id,cid) THEN RETURN 'HELD';END IF;
  IF EXISTS(SELECT 1 FROM private.ai_need_turn_commands WHERE conversation_id=cid AND state='PROCESSING')
   THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 END IF;
 -- A classifier flag is not an account/conversation legal hold. Only that
 -- concrete security message is restricted for the approved90d security
 -- period; unrelated text/facts/location copies continue to be erased.
 IF r='public.ai_messages' AND t->>'safety' IN('REVIEW','BLOCK')
 AND (t->>'created_at')::timestamptz+interval '7776000 seconds'>clock_timestamp()
 THEN RETURN 'HELD';END IF;
 IF r IN('private.ai_task_review_commands','private.ai_task_review_pre_evaluations','private.qa_ai_commands')
 AND t->>'state' IN('PROCESSING','EVALUATING') THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF r='public.ai_structured_facts' AND EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE superseded_by=(t->>'id')::uuid)
 AND t->'superseded_by'='null'::jsonb THEN RETURN 'SHARED_REFERENCE';END IF;
 IF r='private.dispatch_publications_v1' THEN
  IF t->'audience_completed_at'='null'::jsonb AND t->'stopped_at'='null'::jsonb THEN RETURN 'PRODUCER_UNSETTLED';END IF;
  IF EXISTS(SELECT 1 FROM private.dispatch_publication_members_v1 m WHERE m.need_id=j.need_id
    AND private.retention_need_account_held(m.worker_account_id)) THEN RETURN 'HELD';END IF;
 END IF;
 IF r='private.dispatch_match_facts_v1' AND EXISTS(SELECT 1 FROM private.dispatch_publications_v1
  WHERE need_id=j.need_id AND audience_completed_at IS NULL AND stopped_at IS NULL)
 THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF r='private.owned_media_assets' THEN
  IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
   AND media_relation=r AND media_asset_id=(t->>'id')::uuid AND status<>'SUCCEEDED')
  THEN RETURN 'PRODUCER_UNSETTLED';END IF;
  IF t->>'scope'<>'TASK' OR own IS DISTINCT FROM j.account_id THEN RETURN 'SHARED_REFERENCE';END IF;
  IF t->>'dispatch_state'='DISPATCHING' OR t->>'state'='PROCESSING' THEN RETURN 'PRODUCER_UNSETTLED';END IF;
  path:=t->>'storage_path';
  IF path IS NOT NULL THEN
   IF private.closure_erasure_media_protected_v5(j.account_id,path) THEN RETURN 'HELD';END IF;
   IF NOT private.retention_need_media_exclusive(j.need_id,(t->>'id')::uuid) THEN RETURN 'SHARED_REFERENCE';END IF;
   IF NOT EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE job_id=j.id AND asset_id=(t->>'id')::uuid
     AND object_path=path AND state='VERIFIED') OR EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='profile-media' AND name=path)
   THEN RETURN 'STORAGE_PENDING';END IF;
  END IF;
 END IF;
 IF r='public.ai_conversations' AND j.phase='RETENTION_END'
 AND EXISTS(SELECT 1 FROM private.owned_media_assets WHERE conversation_id=cid) THEN RETURN 'STORAGE_PENDING';END IF;
 IF r='public.ai_conversations' AND j.phase='RETENTION_END' AND (
  EXISTS(SELECT 1 FROM private.ai_task_reviews WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_need_turn_commands WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_need_open_commands WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.need_draft_save_commands WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.classification_turn_hints WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM public.ai_messages WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM public.ai_action_proposals WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_pending WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_results WHERE conversation_id=cid)
 ) THEN RETURN 'SHARED_REFERENCE';END IF;
 IF r IN('public.needs','public.need_sensitive','private.need_publication_decisions')
 AND EXISTS(SELECT 1 FROM private.safety_reports WHERE need_id=j.need_id) THEN RETURN 'HELD';END IF;
 IF r='public.needs' AND j.phase='RETENTION_END' THEN
  FOREACH child IN ARRAY private.retention_need_relations() LOOP
   IF child='public.needs' THEN CONTINUE;END IF;
   EXECUTE format('SELECT EXISTS(SELECT 1 FROM %s t WHERE (%s))',child::regclass,private.retention_need_scope(child))
    INTO more USING j.need_id,j.source_scope;
   IF more THEN RETURN 'SHARED_REFERENCE';END IF;
  END LOOP;
 END IF;
 RETURN NULL;
END $function$;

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
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
  AND media_relation=r AND media_asset_id=a.asset_id AND status<>'SUCCEEDED')
 THEN RETURN 'PRODUCER_UNSETTLED';END IF;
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

-- Preserve explicit own-account export context for the Agreement retention successor.
-- Existing dataset identities and ownership filters stay unchanged. Only the
-- canonical version-matched cancellation clock is exported; unknown is NULL.
-- The source projection digest must be measured from this new source cohort.

CREATE OR REPLACE FUNCTION private.data_export_dataset_catalog()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select '[{"key":"account","fields":["activeMode","city","createdAt","email","fullName","id","phone"],"dataClass":"ACCOUNT_IDENTITY","ownershipFilter":"t.id=REQUEST_ACCOUNT"},{"key":"profiles","fields":["bio","city","displayName","headline","id","kind","operatingCountryCode","skills","status","dispatchEligibleSince","dispatchClockSource"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"calendar","fields":["agreementId","endsAt","startsAt","state"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"needs","fields":["countryCode","description","endsAt","executionMode","id","requiredSlots","revision","startsAt","status","timezone","title"],"dataClass":"NEED_PUBLIC","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"needPrivate","fields":["accessNotes","exactAddress","latitude","longitude","needId","resolvedPoints"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"},{"key":"responses","fields":["coveredSlots","createdAt","id","kind","message","needId","needRevision","priceRsd","scopeNote","status"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownQuestions","fields":["createdAt","id","needId","question","status"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.asker_account_id=REQUEST_ACCOUNT"},{"key":"ownAnswers","fields":["answer","createdAt","id","questionId","version"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.answered_by_account_id=REQUEST_ACCOUNT"},{"key":"agreements","fields":["createdAt","currentVersion","id","needId","status","cancelledAt"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT or t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementMessages","fields":["agreementId","body","createdAt","id","agreementVersion","assetIds","voiceAssetId"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"consent","fields":["acceptedAt","id","privacySha256","privacyVersion","termsSha256","termsVersion"],"dataClass":"LEGAL_CONSENT","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"notifications","fields":["body","channel","createdAt","id","readAt","role","state","title"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.recipient_user_id=REQUEST_ACCOUNT"},{"key":"aiMessages","fields":["content","conversationId","createdAt","id","pinEventRevision","role"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"mediaMetadata","fields":["bytesIncluded","createdAt","name"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.bucket_id=''profile-media'' and split_part(t.name,''/'',1)=REQUEST_ACCOUNT::text"},{"key":"exportRequests","fields":["completedAt","id","kind","requestedAt","status"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAudit","fields":["createdAt","entityId","entityType","eventType","id"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.actor_user_id=REQUEST_ACCOUNT"},{"key":"ownAgreementReviews","fields":["agreementId","createdAt","id","rating","tags","comment"],"dataClass":"AGREEMENT_REVIEWS","ownershipFilter":"t.reviewer_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"ownSafetyReports","fields":["agreementId","category","createdAt","id","narrative","needId","reason","status"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.reporter_account_id=REQUEST_ACCOUNT"},{"key":"ownBlocks","fields":["active","revision","targetAccountId","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.blocker_account_id=REQUEST_ACCOUNT"},{"key":"workerAiDrafts","fields":["conversationId","createdAt","profile","profileId","revision","safety","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiReviews","fields":["activate","conversationId","createdAt","id","profile","revision","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiReviews","fields":["conversationId","createdAt","draftId","draftRevision","id","privateFacts","publicFacts","responseDeadline"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiFacts","fields":["conversationId","facts","id"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"workerAiSaves","fields":["createdAt","reviewId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskReviewCommands","fields":["createdAt","needId","needRevision","reviewId","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaClassifications","fields":["createdAt","id","materiality","needId","needRevision","outcome","questionId","state","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaCommands","fields":["createdAt","questionId","status","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT"},{"key":"ownedMediaAssets","fields":["byteSize","bytesIncluded","conversationId","createdAt","height","id","profileId","scope","selected","state","width"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAdmission","fields":["admittedAt","retiredAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAllocations","fields":["allocatedMaximumMicrousd","createdAt","kind","measuredAudioBytes","measuredProviderCharge","measuredTranscriptChars","model","outputTokens","promptTokens","settledAt","settledMicrousd","settlementBasis","totalTokens","usageRecordedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureRequests","fields":["closedAt","id","preparedAt","requestedAt","revision","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureExecution","fields":["closedAt","requestId","requestedAt","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureActions","fields":["dispatchedAt","evidence","kind","state","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMessages","fields":["id","groupId","body","createdAt"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMemberships","fields":["groupId","agreementId","joinedAt","endedAt"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownLocationSnapshots","fields":["agreementId","agreementVersion","latitude","longitude","accuracyMeters","capturedAt","sharedAt"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and a.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownLocationCommands","fields":["agreementId","agreementVersion","kind","state","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"},{"key":"ownAcceptedTaskMedia","fields":["agreementId","agreementVersion","needId","needRevision","state","assets","capturedAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and a.requester_account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCases","fields":["id","caseNumber","channel","topic","title","desiredOutcome","context","status","revision","createdAt","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvents","fields":["id","caseId","sequence","kind","authorRole","body","decisionId","appealId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportDecisions","fields":["id","caseId","caseRevision","outcome","reasonCode","explanation","effect","evidenceIds","priorDecisionId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportAppeals","fields":["id","caseId","decisionId","status","decisionResultId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvidence","fields":["id","caseId","eventId","reference","createdAt","bytesIncluded"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.submitted_by_account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCommands","fields":["kind","state","caseId","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportReadMarkers","fields":["caseId","sequence","updatedAt"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementPhotos","fields":["id","agreementId","agreementVersion","messageId","state","width","height","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownErasureSteps","fields":["generation","ordinal","state","rowsChanged","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementVoice","fields":["id","agreementId","agreementVersion","messageId","state","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || private.closure_taxonomy_export_catalog_v1() || '[{"key":"needRequirements","fields":["needId","criticalConditions","handoff"],"dataClass":"NEED_PUBLIC","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownAgreementPersonalPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}]'::jsonb || '[{"key":"ownClassificationHints","fields":["conversationId","draftRevision","service","mode","ambiguityPrompt","reason","createdAt","consumedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownTaskPreEvaluations","fields":["reviewId","state","outcome","createdAt","settledAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownResponseDeclines","fields":["responseId","responseVersion","status","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownLocationMigrationPreimage","fields":["needId","capturedAt","confirmedAt","points"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT; points only when confirmedByAccountId=REQUEST_ACCOUNT"},{"key":"ownRetentionCursor","fields":["abandonedAt","conversationId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.scope_id=REQUEST_ACCOUNT and scope is not global"}]'::jsonb || '[{"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownApplicationCapacitySnapshots","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt","categoryId"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"r.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"aiPinPending","fields":["conversationId","locationRevision","changedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"aiPinResults","fields":["conversationId","locationRevision","assistantMessage","title","description","createdAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownGroupMedia","fields":["id","groupId","messageId","kind","state","width","height","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"dispatchMatchingFacts","fields":["revision","sourceKind","entityKey","recordedAt","deleted","payload"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.owner_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnPublications","fields":["needId","needRevision","publishedAt","audienceCompletedAt","distributionCompletedAt","stoppedAt","memberCount"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnMemberships","fields":["needId","needRevision","recordedAt","checkedAt","outcome","reasonCodes"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownRetentionJobs","fields":["id","needId","conversationId","agreementId","groupId","mediaAssetId","dataset","phase","status","dueAt","lastCode","createdAt","updatedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownRetentionStorageActions","fields":["id","jobId","assetId","state","createdAt","firstDispatchedAt","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb; $function$;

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
  'agreementId',t.agreement_id,'groupId',t.group_id,'mediaAssetId',t.media_asset_id,'dataset',t.dataset,'phase',t.phase,'status',t.status,'dueAt',t.due_at,'lastCode',t.last_code,'createdAt',t.created_at,'updatedAt',t.updated_at)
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


-- Exact per-row fence; unrelated mutations retain their original guards.
CREATE TRIGGER retention_upload_owned_row_fence BEFORE DELETE OR UPDATE ON private.owned_media_assets
FOR EACH ROW EXECUTE FUNCTION private.retention_upload_row_fence();
CREATE TRIGGER retention_upload_agreement_photo_row_fence BEFORE DELETE OR UPDATE ON private.agreement_photo_uploads_v5
FOR EACH ROW EXECUTE FUNCTION private.retention_upload_row_fence();
CREATE TRIGGER retention_upload_agreement_voice_row_fence BEFORE DELETE OR UPDATE ON private.agreement_voice_uploads_v1
FOR EACH ROW EXECUTE FUNCTION private.retention_upload_row_fence();
CREATE TRIGGER retention_upload_group_row_fence BEFORE DELETE OR UPDATE ON private.group_media_uploads_v5
FOR EACH ROW EXECUTE FUNCTION private.retention_upload_row_fence();

-- Internal helpers are executed only through the existing postgres-owned owner.
REVOKE ALL ON FUNCTION private.retention_upload_binding() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_binding() TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_document(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_document(text,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_candidate(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_candidate(text,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_blocker(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_blocker(jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_lock(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_lock(text,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_retired(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_retired(text,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_project(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_project(text,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_row_fence() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_row_fence() TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_apply_row(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_apply_row(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.claim_upload_retention_job(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.claim_upload_retention_job(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.execute_upload_retention_job(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.execute_upload_retention_job(uuid,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_maintenance(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_maintenance(integer) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions) TO postgres;
REVOKE ALL ON FUNCTION private.retention_upload_storage_delete_allowed(text,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_upload_storage_delete_allowed(text,text,uuid) TO postgres;

-- Declared preimage: the separate827-routine unfinished-upload successor.
-- Shared jobs stay in one table. An Agreement now has distinct MESSAGE/CORE
-- subjects; changing this key is necessary before both datasets can coexist.
ALTER TABLE private.retention_jobs
 DROP CONSTRAINT retention_jobs_dataset_check,
 DROP CONSTRAINT retention_jobs_subject_check,
 DROP CONSTRAINT retention_jobs_attempt_number_check,
 DROP CONSTRAINT retention_jobs_mutation_certificate_check,
 DROP CONSTRAINT retention_jobs_last_code_check,
 DROP CONSTRAINT retention_jobs_account_agreement_key,
 ADD CONSTRAINT retention_jobs_dataset_check CHECK
  (dataset IN('AI_ABANDONED_UNBOUND','NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED','AGREEMENT_CORE')),
 ADD CONSTRAINT retention_jobs_subject_check CHECK(
  (dataset='AI_ABANDONED_UNBOUND' AND conversation_id IS NOT NULL AND need_id IS NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_relation IS NULL AND media_asset_id IS NULL AND phase='RETENTION_END')
  OR(dataset='NEED_TERMINAL_UNAGREED' AND conversation_id IS NULL AND need_id IS NOT NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_relation IS NULL AND media_asset_id IS NULL AND phase IN('PURPOSE_END','RETENTION_END'))
  OR(dataset='AGREEMENT_MESSAGES' AND conversation_id IS NULL AND need_id IS NULL
   AND((agreement_id IS NOT NULL)<>(group_id IS NOT NULL)) AND media_relation IS NULL AND media_asset_id IS NULL AND phase='RETENTION_END')
  OR(dataset='MEDIA_UPLOAD_UNFINISHED' AND conversation_id IS NULL AND need_id IS NULL
   AND agreement_id IS NULL AND group_id IS NULL AND media_asset_id IS NOT NULL
   AND media_relation IS NOT NULL AND media_relation IN('private.owned_media_assets','private.agreement_photo_uploads_v5',
    'private.agreement_voice_uploads_v1','private.group_media_uploads_v5') AND phase='RETENTION_END')
  OR(dataset='AGREEMENT_CORE' AND conversation_id IS NULL AND need_id IS NULL
   AND agreement_id IS NOT NULL AND group_id IS NULL AND media_relation IS NULL AND media_asset_id IS NULL AND phase='RETENTION_END')),
 ADD CONSTRAINT retention_jobs_attempt_number_check CHECK
  (attempt_number>=1 AND(dataset IN('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED','AGREEMENT_CORE') OR attempt_number<=5)),
 ADD CONSTRAINT retention_jobs_mutation_certificate_check CHECK
  (mutation_certificate IS NULL OR(dataset IN('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES','MEDIA_UPLOAD_UNFINISHED','AGREEMENT_CORE')
   AND status='CLAIMED' AND jsonb_typeof(mutation_certificate)='object' AND octet_length(mutation_certificate::text)<=8192)),
 ADD CONSTRAINT retention_jobs_last_code_check CHECK(
  last_code IN('HELD','POLICY_CHANGED','SOURCE_CHANGED','LEASE_EXPIRED','EXECUTION_FAILED','SHARED_REFERENCE','PRODUCER_UNSETTLED','STORAGE_PENDING','TERMINAL_CLOCK_MISSING')
  OR(dataset='AGREEMENT_CORE' AND last_code='ROWS_REMAIN')),
 ADD CONSTRAINT retention_jobs_account_agreement_key UNIQUE(account_id,dataset,agreement_id);

-- Detailed terms are physically absent after the approved lifetime. Existing
-- positive price constraints remain; the added row fence rejects NULL in every
-- ordinary producer and admits it only through an exact retirement certificate.
ALTER TABLE public.marketplace_responses ALTER COLUMN price_rsd DROP NOT NULL;
ALTER TABLE public.marketplace_response_versions ALTER COLUMN price_rsd DROP NOT NULL;

-- Separate AGREEMENT_CORE successor. Apply only after the reviewed unfinished-upload delta.
-- Existing retention_jobs is the single owner; no new scheduler, table or service.
-- The frozen812 input and every existing approved period remain unchanged.

CREATE OR REPLACE FUNCTION private.retention_core_binding()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;m jsonb;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 SELECT retention_execution->'agreementCore' INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF m IS DISTINCT FROM '{"schemaVersion":1,"adapterVersion":"R53_AGREEMENT_CORE_COMPLETED_V1","dataset":"AGREEMENT_CORE","dataClass":"AGREEMENT_CORE","action":"MINIMIZE_COMPLETED_PRESERVE_RECEIPTS","trigger":"CANONICAL_COMPLETED_AGREEMENT","calendarYears":3,"calendarZone":"UTC"}'::jsonb
 OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes WHERE code='AGREEMENT_CORE' AND active AND required)
 OR NOT EXISTS(SELECT 1 FROM private.retention_policy_rules WHERE policy_id=(b->>'policyId')::uuid AND data_class='AGREEMENT_CORE')
 THEN RETURN NULL;END IF;
 RETURN b||jsonb_build_object('dataset','AGREEMENT_CORE','calendarYears',3,'calendarZone','UTC');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_candidate(aid uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE a public.agreements;x public.agreement_execution;r public.marketplace_responses;s jsonb;due_at timestamptz;parties jsonb;
BEGIN
 SELECT * INTO a FROM public.agreements WHERE id=aid;
 IF NOT FOUND OR a.status<>'COMPLETED' OR a.requester_account_id=a.worker_account_id THEN RETURN NULL;END IF;
 SELECT * INTO x FROM public.agreement_execution WHERE agreement_id=a.id;
 IF NOT FOUND OR x.state<>'COMPLETED' OR x.agreement_version<>a.current_version OR x.completed_at IS NULL
 OR NOT isfinite(x.completed_at) OR x.completed_at>statement_timestamp() THEN RETURN NULL;END IF;
 SELECT * INTO r FROM public.marketplace_responses WHERE id=a.selected_response_id;
 IF NOT FOUND OR r.status<>'SELECTED' OR r.need_id<>a.need_id OR r.worker_account_id<>a.worker_account_id
 OR r.worker_profile_id<>a.worker_profile_id OR NOT EXISTS(SELECT 1 FROM public.needs WHERE id=a.need_id AND requester_account_id=a.requester_account_id)
 THEN RETURN NULL;END IF;
 SELECT jsonb_agg(v ORDER BY v) INTO parties FROM unnest(ARRAY[a.requester_account_id,a.worker_account_id]) v;
 due_at:=((x.completed_at AT TIME ZONE 'UTC')+interval '3 years') AT TIME ZONE 'UTC';
 s:=jsonb_build_object('schema','R53_AGREEMENT_CORE_COMPLETED_V1','agreementId',a.id,'agreementVersion',a.current_version,
  'needId',a.need_id,'selectedResponseId',a.selected_response_id,'accountId',a.requester_account_id,
  'workerAccountId',a.worker_account_id,'parties',parties,'completedAt',x.completed_at,'dueAt',due_at);
 RETURN s||jsonb_build_object('sha256',encode(extensions.digest(s::text,'sha256'),'hex'),'due',due_at<=statement_timestamp());
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_blocker(v jsonb)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE aid uuid;nid uuid;
BEGIN
 IF v IS NULL THEN RETURN 'SOURCE_CHANGED';END IF;
 aid:=(v->>'agreementId')::uuid;nid:=(v->>'needId')::uuid;
 -- CLOSED is a finished lifecycle, not an everlasting exemption from this
 -- approved period. A live closure retains exclusive ownership until settled.
 IF EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING')
 THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.active
  AND h.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties'))
  AND(h.conversation_id IS NULL OR EXISTS(SELECT 1 FROM private.retention_need_conversations(nid) c WHERE c.id=h.conversation_id)))
 THEN RETURN 'HELD';END IF;
 -- A concrete live case/appeal protects the shared source. Resolved snapshots
 -- and ratings remain in their own restricted/reputation classes. A historical
 -- problem flag alone does not claim an unresolved case three years later.
 IF EXISTS(SELECT 1 FROM private.safety_reports r WHERE (r.agreement_id=aid OR(r.agreement_id IS NULL AND r.need_id=nid))
  AND r.status IN('RECEIVED','IN_REVIEW'))
 OR EXISTS(SELECT 1 FROM private.support_cases_v5 c WHERE
  ((c.context->>'kind'='AGREEMENT' AND c.context->>'id'=aid::text)
   OR(c.context->>'kind'='TASK' AND c.context->>'id'=nid::text)
   OR EXISTS(SELECT 1 FROM private.support_evidence_v5 e WHERE e.case_id=c.id
    AND((e.source_kind='AGREEMENT' AND e.source_id=aid) OR(e.source_kind='TASK' AND e.source_id=nid))))
  AND(c.status NOT IN('DECIDED','CLOSED') OR EXISTS(SELECT 1 FROM private.support_appeals_v5 p WHERE p.case_id=c.id AND p.status<>'DECIDED')))
 THEN RETURN 'HELD';END IF;
 IF EXISTS(SELECT 1 FROM public.agreement_change_proposals WHERE agreement_id=aid AND status='PENDING')
 THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF EXISTS(SELECT 1 FROM public.agreement_versions WHERE agreement_id=aid
  AND created_by_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')))
 OR EXISTS(SELECT 1 FROM public.agreement_change_proposals WHERE agreement_id=aid
  AND(proposed_by_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties'))
   OR(responded_by_account_id IS NOT NULL AND responded_by_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')))))
 OR EXISTS(SELECT 1 FROM public.agreement_execution WHERE agreement_id=aid AND problem_opened_by IS NOT NULL
  AND problem_opened_by NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')))
 OR EXISTS(SELECT 1 FROM private.agreement_personal_periods WHERE agreement_id=aid
  AND account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')))
 OR EXISTS(SELECT 1 FROM private.worker_calendar_events WHERE agreement_id=aid AND worker_account_id::text<>v->>'workerAccountId')
 OR EXISTS(SELECT 1 FROM public.access_grants WHERE agreement_id=aid
  AND(granted_by_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties'))
   OR granted_to_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties'))))
 OR EXISTS(SELECT 1 FROM private.agreement_location_commands WHERE agreement_id=aid
  AND actor_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')))
 OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE agreement_id=aid AND account_id::text<>v->>'accountId')
 OR EXISTS(SELECT 1 FROM private.media_evidence_refs_v5 WHERE source_kind='AGREEMENT_VERSION' AND source_id=aid
  AND account_id::text<>v->>'accountId')
 OR EXISTS(SELECT 1 FROM private.response_application_snapshots sn JOIN public.agreements a ON a.selected_response_id=sn.response_id
  WHERE a.id=aid AND sn.worker_profile_id<>a.worker_profile_id)
 OR EXISTS(SELECT 1 FROM private.dispatch_match_facts_v1 f WHERE f.source_kind=10 AND f.payload->>'agreement_id'=aid::text
  AND(f.owner_account_id::text IS DISTINCT FROM v->>'workerAccountId' OR f.peer_account_id IS NOT NULL))
 THEN RETURN 'SOURCE_CHANGED';END IF;
 RETURN NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_lock(aid uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE v jsonb;u uuid;
BEGIN
 v:=private.retention_core_candidate(aid);IF v IS NULL THEN RETURN false;END IF;
 -- The same support source barrier used by support_reference_v5. A new case
 -- cannot race the final evidence decision. Try acquisition never waits in a
 -- cycle against an ordinary writer that already owns a parent row.
 IF NOT pg_try_advisory_xact_lock(private.support_operator_key_v5()) THEN RETURN false;END IF;
 FOR u IN SELECT value::uuid FROM jsonb_array_elements_text(v->'parties') ORDER BY value LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(u))
   OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||u::text,0))
   OR NOT pg_try_advisory_xact_lock(private.media_evidence_key_v5(u)) THEN RETURN false;END IF;
 END LOOP;
 PERFORM 1 FROM public.needs WHERE id=(v->>'needId')::uuid FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN RETURN false;END IF;
 PERFORM 1 FROM public.agreements WHERE id=aid FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN RETURN false;END IF;
 PERFORM 1 FROM public.agreement_execution WHERE agreement_id=aid FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN RETURN false;END IF;
 PERFORM 1 FROM public.marketplace_responses WHERE id=(v->>'selectedResponseId')::uuid FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN false;END IF;
 RETURN private.retention_core_candidate(aid) IS NOT NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_relations()
RETURNS text[] LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 SELECT ARRAY[
 'public.agreement_versions','public.agreement_change_proposals','public.agreement_execution',
 'private.agreement_location_points','private.agreement_personal_periods','private.worker_calendar_events','public.access_grants',
 'private.media_evidence_refs_v5','private.agreement_media_snapshots_v5',
 'public.marketplace_responses','public.marketplace_response_versions','private.response_application_snapshots','private.response_submit_commands',
 'private.dispatch_match_facts_v1'
 ]::text[];
$function$;

CREATE OR REPLACE FUNCTION private.retention_core_scope(r text)
RETURNS text LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 CASE r
 WHEN 'public.agreement_versions','public.agreement_change_proposals','public.agreement_execution',
  'private.agreement_personal_periods','private.worker_calendar_events','public.access_grants','private.agreement_media_snapshots_v5'
  THEN RETURN 't.agreement_id=$1';
 WHEN 'private.agreement_location_points' THEN
  RETURN 'EXISTS(SELECT 1 FROM private.agreement_location_commands c WHERE c.actor_account_id=t.actor_account_id AND c.client_request_id=t.client_request_id AND c.agreement_id=$1)';
 WHEN 'private.media_evidence_refs_v5' THEN RETURN 't.source_kind=''AGREEMENT_VERSION'' AND t.source_id=$1';
 WHEN 'private.dispatch_match_facts_v1' THEN
  RETURN 't.source_kind=10 AND t.owner_account_id=($2->>''workerAccountId'')::uuid AND t.payload->>''agreement_id''=$1::text';
 WHEN 'public.marketplace_responses' THEN RETURN 't.id=($2->>''selectedResponseId'')::uuid AND t.need_id=($2->>''needId'')::uuid AND t.worker_account_id=($2->>''workerAccountId'')::uuid';
 WHEN 'public.marketplace_response_versions','private.response_application_snapshots' THEN RETURN 't.response_id=($2->>''selectedResponseId'')::uuid';
 WHEN 'private.response_submit_commands' THEN RETURN 't.response_id=($2->>''selectedResponseId'')::uuid AND t.worker_account_id=($2->>''workerAccountId'')::uuid';
 ELSE RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';
 END CASE;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_patch(r text,t jsonb)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE p jsonb;marker constant jsonb:='{"schemaVersion":1,"retentionState":"EXPIRED","adapterVersion":"R53_AGREEMENT_CORE_COMPLETED_V1","scope_note":""}'::jsonb;
BEGIN
 IF r IS NULL OR t IS NULL OR NOT(r=ANY(private.retention_core_relations())) THEN
  RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';END IF;
 CASE r
 WHEN 'private.agreement_location_points','private.agreement_personal_periods','private.worker_calendar_events','public.access_grants',
  'private.media_evidence_refs_v5','private.agreement_media_snapshots_v5','private.dispatch_match_facts_v1' THEN
  RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 WHEN 'public.agreement_versions' THEN
  p:=jsonb_build_object('terms',marker,'content_hash',encode(extensions.digest(
   jsonb_build_object('agreementId',t->'agreement_id','version',t->'version','retention',marker)::text,'sha256'),'hex'));
 WHEN 'public.agreement_change_proposals' THEN
  p:=jsonb_build_object('proposed_terms',marker,'reason',NULL,'content_hash',encode(extensions.digest(
   jsonb_build_object('proposalId',t->'id','baseVersion',t->'base_version','retention',marker)::text,'sha256'),'hex'));
 WHEN 'public.agreement_execution' THEN
  p:=jsonb_build_object('worker_marked_done_at',NULL,'requester_deadline_at',NULL,
   'problem_opened_at',NULL,'problem_narrative',NULL,'problem_opened_by',NULL);
 WHEN 'public.marketplace_responses' THEN
  p:=jsonb_build_object('price_rsd',NULL,'price_basis',NULL,'scope_note','','bounded_message','',
   'proposed_start_at',NULL,'proposed_end_at',NULL);
 WHEN 'public.marketplace_response_versions' THEN
  p:=jsonb_build_object('price_rsd',NULL,'price_basis',NULL,'scope_note','','proposed_start_at',NULL,'proposed_end_at',NULL,
   'content_hash',encode(extensions.digest(
    jsonb_build_object('responseId',t->'response_id','version',t->'version','retention',marker)::text,'sha256'),'hex'));
 WHEN 'private.response_application_snapshots' THEN
  -- This child has no dependent receipt. Identity/version remain in the
  -- response and command ledgers; old personal declarations have no new use.
  RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 WHEN 'private.response_submit_commands' THEN
  p:=jsonb_build_object('result',marker||jsonb_build_object('responseId',t->'response_id',
   'applicationId',t->'response_id','version',t->'response_version','authoritative',true));
 END CASE;
 IF NOT EXISTS(SELECT 1 FROM jsonb_each(p) x WHERE t->x.key IS DISTINCT FROM x.value) THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('operation','UPDATE','patch',p);
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_mutation_allowed(rel oid,op text,before_row jsonb,after_row jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;
BEGIN
 IF op NOT IN('UPDATE','DELETE') OR before_row IS NULL OR(op='UPDATE' AND after_row IS NULL)
 OR NOT(rel::regclass::text=ANY(private.retention_core_relations())) THEN RETURN false;END IF;
 SELECT mutation_certificate INTO c FROM private.retention_jobs WHERE dataset='AGREEMENT_CORE' AND status='CLAIMED'
  AND lease_until>clock_timestamp() AND mutation_certificate->>'backendPid'=pg_backend_pid()::text
  AND mutation_certificate->>'transactionId'=txid_current()::text AND mutation_certificate->>'relationOid'=rel::text
  AND mutation_certificate->>'operation'=op
  AND mutation_certificate->>'beforeSha256'=encode(extensions.digest(before_row::text,'sha256'),'hex');
 RETURN FOUND AND c IS NOT NULL AND(c->>'afterSha256') IS NOT DISTINCT FROM
  CASE WHEN after_row IS NOT NULL THEN encode(extensions.digest(after_row::text,'sha256'),'hex') END;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_job_admitted(t jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE v jsonb;b jsonb;
BEGIN
 IF t->>'dataset' IS DISTINCT FROM 'AGREEMENT_CORE' OR t->>'phase' IS DISTINCT FROM 'RETENTION_END'
 OR t->>'status' IS DISTINCT FROM 'CLAIMED' OR t->>'agreement_id' IS NULL
 OR t->>'group_id' IS NOT NULL OR t->>'need_id' IS NOT NULL OR t->>'conversation_id' IS NOT NULL
 OR t->>'media_relation' IS NOT NULL OR t->>'media_asset_id' IS NOT NULL THEN RETURN false;END IF;
 v:=private.retention_core_candidate((t->>'agreement_id')::uuid);b:=private.retention_core_binding();
 RETURN v IS NOT NULL AND v->'due'='true'::jsonb AND b IS NOT NULL
  AND coalesce(private.retention_ai_source_ready(),false)
  AND t->>'account_id'=v->>'accountId' AND t->>'source_sha256'=v->>'sha256'
  AND t->'source_scope'=v AND t->>'policy_id'=b->>'policyId' AND t->>'policy_sha256'=b->>'sha256'
  AND(t->>'due_at')::timestamptz=(v->>'dueAt')::timestamptz
  AND(t->>'lease_until')::timestamptz>clock_timestamp()
  AND private.retention_core_blocker(v) IS NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_apply_row(jid uuid,r text,row_tid tid,before_row jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE j private.retention_jobs;actual jsonb;p jsonb;after_row jsonb;op text;assignment text;changed integer;
BEGIN
 SELECT * INTO j FROM private.retention_jobs WHERE id=jid FOR UPDATE;
 IF NOT FOUND OR NOT coalesce(private.retention_core_job_admitted(to_jsonb(j)),false)
 OR NOT(r=ANY(private.retention_core_relations())) THEN RAISE EXCEPTION 'RETENTION_MUTATION_INVALID' USING ERRCODE='42501';END IF;
 IF r='private.dispatch_match_facts_v1' THEN
  -- The existing publication/GC barrier protects an unfinished as-of audience.
  -- Only this old calendar copy waits; every independent fixed-patch row can progress.
  IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:dispatch-fact-gc:v1',0))
   OR EXISTS(SELECT 1 FROM private.dispatch_publications_v1 WHERE audience_completed_at IS NULL AND stopped_at IS NULL)
   THEN RETURN false;END IF;
 END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE ctid=$3 AND(%s) FOR UPDATE',r::regclass,private.retention_core_scope(r))
  INTO actual USING j.agreement_id,j.source_scope,row_tid;
 IF actual IS NULL OR actual IS DISTINCT FROM before_row THEN RETURN false;END IF;
 p:=private.retention_core_patch(r,actual);IF p IS NULL THEN RETURN false;END IF;
 op:=p->>'operation';after_row:=CASE WHEN op='UPDATE' THEN actual||(p->'patch') END;
 UPDATE private.retention_jobs SET mutation_certificate=jsonb_build_object('backendPid',pg_backend_pid(),'transactionId',txid_current()::text,
  'relationOid',r::regclass::oid::text,'operation',op,'beforeSha256',encode(extensions.digest(actual::text,'sha256'),'hex'),
  'afterSha256',CASE WHEN after_row IS NOT NULL THEN encode(extensions.digest(after_row::text,'sha256'),'hex') END) WHERE id=j.id;
 IF op='DELETE' THEN
  EXECUTE format('DELETE FROM %s t WHERE ctid=$3 AND(%s) AND to_jsonb(t)=$4',r::regclass,private.retention_core_scope(r))
   USING j.agreement_id,j.source_scope,row_tid,actual;
 ELSE
  SELECT string_agg(format('%1$I=x.%1$I',key),',' ORDER BY key) INTO assignment FROM jsonb_object_keys(p->'patch') k(key);
  EXECUTE format('UPDATE %s t SET %s FROM jsonb_populate_record(NULL::%s,$5) x WHERE t.ctid=$3 AND(%s) AND to_jsonb(t)=$4',
   r::regclass,assignment,r::regclass,private.retention_core_scope(r))
   USING j.agreement_id,j.source_scope,row_tid,actual,after_row;
 END IF;
 GET DIAGNOSTICS changed=ROW_COUNT;
 UPDATE private.retention_jobs SET mutation_certificate=NULL WHERE id=j.id;
 RETURN changed=1;
END $function$;

CREATE OR REPLACE FUNCTION private.claim_core_retention_job(p_account_id uuid DEFAULT NULL::uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;c record;v jsonb;j private.retention_jobs;token uuid;moment timestamptz;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 b:=private.retention_core_binding();IF b IS NULL THEN RETURN jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');END IF;
 FOR c IN SELECT a.id,a.requester_account_id,x.completed_at,coalesce(j0.next_attempt_at,'-infinity'::timestamptz) retry_at
  FROM public.agreements a JOIN public.agreement_execution x ON x.agreement_id=a.id
  LEFT JOIN private.retention_jobs j0 ON j0.dataset='AGREEMENT_CORE' AND j0.agreement_id=a.id AND j0.account_id=a.requester_account_id
  WHERE a.status='COMPLETED' AND x.state='COMPLETED' AND x.agreement_version=a.current_version
   AND x.completed_at IS NOT NULL AND isfinite(x.completed_at)
   -- Indexed broad prefilter only; the candidate's UTC calendar anniversary
   -- decides eligibility, including a February29 anniversary on February28.
   AND x.completed_at<=statement_timestamp()-interval '1095 days'
   AND(p_account_id IS NULL OR p_account_id IN(a.requester_account_id,a.worker_account_id))
   AND(j0.id IS NULL OR(j0.status<>'SUCCEEDED' AND coalesce(j0.next_attempt_at,'-infinity'::timestamptz)<=clock_timestamp()
    AND(j0.status<>'CLAIMED' OR j0.lease_until<=clock_timestamp())))
  ORDER BY retry_at,x.completed_at,a.id
 LOOP
  -- No fixed prefix before locks: held/closed-in-progress subjects cannot
  -- indefinitely hide a later independent due Agreement.
  IF NOT private.retention_core_lock(c.id) THEN CONTINUE;END IF;
  v:=private.retention_core_candidate(c.id);
  IF v IS NULL OR v->'due' IS DISTINCT FROM 'true'::jsonb OR private.retention_core_blocker(v) IS NOT NULL THEN CONTINUE;END IF;
  SELECT * INTO j FROM private.retention_jobs WHERE dataset='AGREEMENT_CORE' AND agreement_id=c.id
   AND account_id=c.requester_account_id FOR UPDATE;
  moment:=clock_timestamp();
  IF FOUND AND(j.status='SUCCEEDED' OR j.next_attempt_at>moment OR(j.status='CLAIMED' AND j.lease_until>moment)) THEN CONTINUE;END IF;
  token:=gen_random_uuid();
  IF j.id IS NULL THEN
   INSERT INTO private.retention_jobs(account_id,agreement_id,dataset,phase,status,attempt_id,attempt_number,lease_until,
    policy_id,policy_sha256,source_sha256,source_scope,due_at)
   VALUES(c.requester_account_id,c.id,'AGREEMENT_CORE','RETENTION_END','CLAIMED',token,1,moment+interval '120 seconds',
    (b->>'policyId')::uuid,b->>'sha256',v->>'sha256',v,(v->>'dueAt')::timestamptz) RETURNING * INTO j;
  ELSE
   UPDATE private.retention_jobs SET status='CLAIMED',attempt_id=token,attempt_number=attempt_number+1,lease_until=moment+interval '120 seconds',
    policy_id=(b->>'policyId')::uuid,policy_sha256=b->>'sha256',source_sha256=v->>'sha256',source_scope=v,due_at=(v->>'dueAt')::timestamptz,
    next_attempt_at=NULL,last_code=NULL,result=NULL,mutation_certificate=NULL,updated_at=moment WHERE id=j.id RETURNING * INTO j;
  END IF;
  RETURN jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,
   'dataset',j.dataset,'phase',j.phase,'policyVersion',b->>'policyVersion');
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.execute_core_retention_job(p_job_id uuid,p_attempt_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;r text;t record;code text;changed integer:=0;remaining boolean:=false;more boolean;answer jsonb;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id AND dataset='AGREEMENT_CORE';
 IF NOT FOUND OR j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 IF NOT private.retention_core_lock(j.agreement_id) THEN
  RETURN jsonb_build_object('jobId',j.id,'dataset',j.dataset,'status','WAITING','code','PRODUCER_UNSETTLED','idempotentReplay',false);END IF;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 b:=private.retention_core_binding();v:=private.retention_core_candidate(j.agreement_id);
 code:=CASE WHEN j.status<>'CLAIMED' OR j.lease_until<=clock_timestamp() THEN 'LEASE_EXPIRED'
  WHEN b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 THEN 'POLICY_CHANGED'
  WHEN NOT coalesce(private.retention_ai_source_ready(),false) OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256
   OR v->'due' IS DISTINCT FROM 'true'::jsonb OR j.account_id::text IS DISTINCT FROM v->>'accountId' THEN 'SOURCE_CHANGED'
  ELSE private.retention_core_blocker(v) END;
 IF code IS NULL THEN
  FOREACH r IN ARRAY private.retention_core_relations() LOOP
   FOR t IN EXECUTE format('SELECT t.ctid row_tid,to_jsonb(t) document FROM %s t WHERE(%s) AND private.retention_core_patch($3,to_jsonb(t)) IS NOT NULL ORDER BY t.ctid LIMIT $4 FOR UPDATE SKIP LOCKED',
    r::regclass,private.retention_core_scope(r)) USING j.agreement_id,j.source_scope,r,100-changed LOOP
    IF private.retention_core_apply_row(j.id,r,t.row_tid,t.document) THEN changed:=changed+1;END IF;
   END LOOP;
   EXIT WHEN changed>=100;
  END LOOP;
  FOREACH r IN ARRAY private.retention_core_relations() LOOP
   EXECUTE format('SELECT EXISTS(SELECT 1 FROM %s t WHERE(%s) AND private.retention_core_patch($3,to_jsonb(t)) IS NOT NULL)',
    r::regclass,private.retention_core_scope(r)) INTO more USING j.agreement_id,j.source_scope,r;
   remaining:=remaining OR more;
  END LOOP;
  IF remaining THEN code:='ROWS_REMAIN';END IF;
 END IF;
 answer:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'phase',j.phase,
  'status',CASE WHEN code IS NULL THEN 'SUCCEEDED' WHEN code='ROWS_REMAIN' THEN 'WAITING' ELSE 'BLOCKED' END,
  'code',code,'rowsMinimized',changed,'receiptPreserved',true,'idempotentReplay',false);
 UPDATE private.retention_jobs SET status=answer->>'status',last_code=code,result=answer,mutation_certificate=NULL,
  next_attempt_at=CASE WHEN code IS NOT NULL THEN clock_timestamp()+interval '60 seconds' END,updated_at=clock_timestamp()
  WHERE id=j.id;
 RETURN answer;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_maintenance(p_batch integer DEFAULT 25)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE i integer;j jsonb;r jsonb;finished integer:=0;deferred integer:=0;
BEGIN
 FOR i IN 1..greatest(1,least(coalesce(p_batch,25),25)) LOOP
  j:=private.claim_core_retention_job();IF j->>'kind'<>'CLAIMED' THEN EXIT;END IF;
  r:=private.execute_core_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
  IF r->>'status'='SUCCEEDED' THEN finished:=finished+1;ELSE deferred:=deferred+1;END IF;
 END LOOP;
 RETURN jsonb_build_object('minimizedAgreements',finished,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_subject(r text,d jsonb)
RETURNS uuid LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE aid uuid;
BEGIN
 IF d IS NULL OR NOT(r=ANY(private.retention_core_relations())) THEN RETURN NULL;END IF;
 CASE r
 WHEN 'public.marketplace_responses' THEN
  SELECT id INTO aid FROM public.agreements WHERE selected_response_id=(d->>'id')::uuid;
 WHEN 'public.marketplace_response_versions','private.response_application_snapshots','private.response_submit_commands' THEN
  SELECT id INTO aid FROM public.agreements WHERE selected_response_id=(d->>'response_id')::uuid;
 WHEN 'private.agreement_location_points' THEN
  SELECT agreement_id INTO aid FROM private.agreement_location_commands
   WHERE actor_account_id=(d->>'actor_account_id')::uuid AND client_request_id=(d->>'client_request_id')::uuid;
 WHEN 'private.media_evidence_refs_v5' THEN
  IF d->>'source_kind'='AGREEMENT_VERSION' THEN aid:=(d->>'source_id')::uuid;END IF;
 WHEN 'private.dispatch_match_facts_v1' THEN
  IF d->>'source_kind'='10' THEN aid:=(d#>>'{payload,agreement_id}')::uuid;END IF;
 ELSE aid:=(d->>'agreement_id')::uuid;
 END CASE;
 RETURN aid;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_row_fence()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE r text:=TG_TABLE_SCHEMA||'.'||TG_TABLE_NAME;
 before_row jsonb:=CASE WHEN TG_OP<>'INSERT' THEN to_jsonb(OLD) END;
 after_row jsonb:=CASE WHEN TG_OP<>'DELETE' THEN to_jsonb(NEW) END;
 prior_id uuid;next_id uuid;
BEGIN
 IF TG_OP IN('UPDATE','DELETE') AND(
  private.retention_core_mutation_allowed(TG_RELID,TG_OP,before_row,after_row)
  OR(auth.role()='service_role' AND private.closure_redaction_allowed_v5(TG_RELID,TG_OP,before_row,after_row))) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;
 -- SQL NULL replaces an expired price, never a fictitious zero. Only the
 -- exact fixed-patch certificate can create that new terminal representation.
 IF TG_OP IN('INSERT','UPDATE') AND r IN('public.marketplace_responses','public.marketplace_response_versions')
 AND after_row->>'price_rsd' IS NULL THEN RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';END IF;
 prior_id:=private.retention_core_subject(r,before_row);next_id:=private.retention_core_subject(r,after_row);
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='AGREEMENT_CORE'
  AND agreement_id IN(prior_id,next_id)) THEN RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';END IF;
 IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_document(aid uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
 -- This projection describes persisted minimization, never merely the passage
 -- of time or a queued job. Both terminal facts and the exact tombstone must
 -- exist. The second shape is the same tombstone after AF-D22's empty scope.
 SELECT jsonb_build_object('schemaVersion',1,'state','MINIMIZED','calendarYears',3,'calendarZone','UTC',
  'completedAt',x.completed_at,'coveredSlots',r.covered_slots)
 FROM public.agreements a JOIN public.agreement_execution x ON x.agreement_id=a.id AND x.agreement_version=a.current_version
 JOIN public.agreement_versions v ON v.agreement_id=a.id AND v.version=a.current_version
 JOIN public.marketplace_responses r ON r.id=a.selected_response_id AND r.worker_account_id=a.worker_account_id
 WHERE a.id=aid AND a.status='COMPLETED' AND x.state='COMPLETED' AND x.completed_at IS NOT NULL AND isfinite(x.completed_at)
 AND v.terms IN(
  '{"schemaVersion":1,"retentionState":"EXPIRED","adapterVersion":"R53_AGREEMENT_CORE_COMPLETED_V1"}'::jsonb,
  '{"schemaVersion":1,"retentionState":"EXPIRED","adapterVersion":"R53_AGREEMENT_CORE_COMPLETED_V1","scope_note":""}'::jsonb)
 AND EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='AGREEMENT_CORE' AND agreement_id=a.id);
$function$;

CREATE OR REPLACE FUNCTION private.retention_core_read_projection(kind text,doc jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE aid uuid;retained jsonb;patch jsonb;
BEGIN
 IF doc IS NULL THEN RETURN NULL;END IF;
 CASE kind
 WHEN 'AGREEMENT' THEN aid:=(doc->>'id')::uuid;
 WHEN 'APPLICATION' THEN aid:=(doc->>'agreementId')::uuid;
 WHEN 'APPLICATION_COMMAND' THEN
  SELECT id INTO aid FROM public.agreements WHERE selected_response_id=(doc->>'id')::uuid
   AND need_id=(doc->>'need_id')::uuid AND worker_account_id=(doc->>'worker_account_id')::uuid;
 ELSE RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';
 END CASE;
 IF aid IS NULL THEN RETURN doc;END IF;
 retained:=private.retention_core_document(aid);IF retained IS NULL THEN RETURN doc;END IF;
 IF kind='AGREEMENT' THEN
  -- Keep canonical needId/applicationId receipt identity for the existing grouped page.
  -- The client hides links to expired content while retaining the group key.
  patch:=jsonb_build_object('title','Završen Dogovor','terms',NULL,'requiredSlots',NULL,'startsAt',NULL,
   'approximateArea',NULL,'approximateCity',NULL,
   'problemOpened',false,'requesterDeadlineAt',NULL,'myPhoneShared',false,'theirPhone',NULL,'pendingChange',NULL,'ratingDue',false);
 ELSIF kind='APPLICATION' THEN
  patch:=jsonb_build_object('title','Završena saradnja','description',NULL,'scopeNote','','approximateArea',NULL,'approximateCity',NULL,
   'priceRsd',NULL,'applicationPriceBasis',NULL,'applicationPriceMode',NULL,'priceMode',NULL,'priceBasis',NULL,
   'requiredSlots',NULL,'startsAt',NULL,'endsAt',NULL,'scheduleKind',NULL,'executionLocationMode',NULL,'taskTimezone',NULL,'executionScope',NULL,
   'requiresStaleReview',false,'attentionRequired',false,'canWithdraw',false,'priceReviewRequired',false,'calendarConflict',false);
 ELSE
  patch:=jsonb_build_object('price_rsd',NULL,'price_basis',NULL,'scope_note','','proposed_start_at',NULL,'proposed_end_at',NULL,
   'execution_scope',NULL,'agreement_id',aid);
 END IF;
 RETURN doc||patch||jsonb_build_object('coreRetention',retained);
END $function$;

CREATE OR REPLACE FUNCTION private.closure_guard_owned_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r jsonb; prior jsonb; a uuid; b uuid;
begin

 IF TG_OP IN('UPDATE','DELETE') AND private.retention_core_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 -- Existing private queue, exact admitted CORE subject. Closed accounts are
 -- eligible only for this approved lifetime; every live closure still blocks.
 IF TG_TABLE_SCHEMA='private' AND TG_TABLE_NAME='retention_jobs' AND TG_OP IN('INSERT','UPDATE')
 AND to_jsonb(NEW)->>'dataset'='AGREEMENT_CORE' AND to_jsonb(NEW)->>'status'='CLAIMED'
 AND coalesce(private.retention_core_job_admitted(to_jsonb(NEW)),false) THEN RETURN NEW;END IF;
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 r:=case when tg_op='DELETE' then to_jsonb(old) else to_jsonb(new) end;
 prior:=case when tg_op='INSERT' then '{}'::jsonb else to_jsonb(old) end;
 if tg_table_name='needs' and tg_op='UPDATE' and (r->>'status') is distinct from (prior->>'status') and (r->>'status') in('CANCELLED','COMPLETED','EXPIRED','ARCHIVED') then return new; end if;
 if tg_table_name='marketplace_responses' and tg_op='UPDATE' and (r->>'status') is distinct from (prior->>'status') and (r->>'status') in('WITHDRAWN','EXPIRED','NOT_SELECTED','STALE') then return new; end if;
 if tg_table_name='agreements' and tg_op='UPDATE' and (r->>'status') is distinct from (prior->>'status') and (r->>'status') in('CANCELLED','COMPLETED') then return new; end if;
 if tg_table_name='agreement_versions' and tg_op='UPDATE' and (r->>'status')='CANCELLED' then return new; end if;
 if tg_table_name='agreement_change_proposals' and tg_op='UPDATE' and (r->>'status') not in('PENDING','ACCEPTED') then return new; end if;
 if tg_table_name='access_grants' and tg_op='UPDATE' and (r->>'status')='REVOKED' then return new; end if;
 if tg_table_name='notification_push_devices' and tg_op='UPDATE' and (r->>'active')::boolean is false
  and (r->>'user_id')=(prior->>'user_id') and (r->>'expo_push_token')=(prior->>'expo_push_token') and (r->>'platform')=(prior->>'platform') then return new; end if;
 if tg_table_name='ai_need_turn_commands' and tg_op='UPDATE' and (prior->>'state')='PROCESSING' and (r->>'state') in('SUCCEEDED','FAILED') then return new; end if;
 -- Export remains a separate request/read/cancel capability; only a new
 -- processing claim is fenced. Existing attempts can settle without new work.
 if tg_table_name='data_export_requests' and (r->>'status')<>'PROCESSING' then
  if tg_op='DELETE' then return old; end if; return new;
 end if;
 if tg_table_name='retention_jobs' and (r->>'status')<>'CLAIMED' then return new; end if;
 if tg_argv[0]='ACCOUNT' then a:=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='PROFILE' then select account_id into a from public.app_profiles where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='NEED' then select requester_account_id into a from public.needs where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='CONVERSATION' then select account_id into a from public.ai_conversations where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='PAIR' then a:=(r->>tg_argv[1])::uuid;b:=(r->>tg_argv[2])::uuid;
 elsif tg_argv[0]='AGREEMENT' then select requester_account_id,worker_account_id into a,b from public.agreements where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='RESPONSE' then select n.requester_account_id,m.worker_account_id into a,b from public.marketplace_responses m join public.needs n on n.id=m.need_id where m.id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='APPLICATION' then select requester_account_id into a from public.needs where id=(r->>'need_id')::uuid;b:=(r->>'worker_account_id')::uuid;
 else raise exception 'CLOSURE_CONTEXT_INVALID' using errcode='42501'; end if;
 perform private.closure_assert_open(a,b);
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$function$;



CREATE OR REPLACE FUNCTION private.safety_guard_interaction_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.agreements; other uuid;
begin

 IF TG_OP IN('UPDATE','DELETE') AND private.retention_core_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_table_name='marketplace_responses' then
  if new.status not in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED') then return new; end if;
  select requester_account_id into other from public.needs where id=new.need_id;
  perform private.safety_assert_pair(new.worker_account_id,other);
 elsif tg_table_name='agreements' then
  perform private.safety_assert_pair(new.requester_account_id,new.worker_account_id);
 elsif tg_table_name='agreement_messages' then
  select * into a from public.agreements where id=new.agreement_id;
  perform private.safety_assert_pair(a.requester_account_id,a.worker_account_id);
 elsif tg_table_name='agreement_change_proposals' then
  if tg_op='UPDATE' and new.status<>'ACCEPTED' then return new; end if;
  select * into a from public.agreements where id=new.agreement_id;
  perform private.safety_assert_pair(a.requester_account_id,a.worker_account_id);
 elsif tg_table_name='access_grants' then
  if new.status<>'GRANTED' then return new; end if;
  perform private.safety_assert_pair(new.granted_by_account_id,new.granted_to_account_id);
 end if;
 return new;
end;
$function$;



CREATE OR REPLACE FUNCTION private.set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin

 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE') AND private.retention_core_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;
 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  new.updated_at := statement_timestamp();
  return new;
end;
$function$;



CREATE OR REPLACE FUNCTION private.media_evidence_immutable_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin

 IF TG_OP IN('UPDATE','DELETE') AND private.retention_core_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 raise exception 'MEDIA_EVIDENCE_IMMUTABLE' using errcode='55000';end $function$;



CREATE OR REPLACE FUNCTION public.rpc_propose_agreement_change_v2(p_agreement_id uuid, p_expected_version integer, p_patch jsonb, p_reason text, p_client_request_id text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_agreement public.agreements%rowtype;
  v_current public.agreement_versions%rowtype;
  v_existing public.agreement_change_proposals%rowtype;
  v_terms jsonb;
  v_hash text;
  v_id uuid;
  v_start timestamptz; v_end timestamptz;
  v_old_start timestamptz; v_old_end timestamptz;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if jsonb_typeof(p_patch) is distinct from 'object' or p_patch = '{}'::jsonb then
    raise exception 'CHANGE_PATCH_REQUIRED' using errcode='22023';
  end if;
  if p_expected_version is null or p_expected_version < 1 then
    raise exception 'VERSION_REQUIRED' using errcode='22023';
  end if;
  if coalesce(btrim(p_client_request_id),'') = '' then
    raise exception 'CLIENT_REQUEST_ID_REQUIRED' using errcode='22023';
  end if;
  if exists (select 1 from jsonb_object_keys(p_patch) k
    where k not in ('price_rsd','currency','proposed_start_at','proposed_end_at','scope_note')) then
    raise exception 'UNSUPPORTED_CHANGE_FIELD' using errcode='22023';
  end if;

  if char_length(p_client_request_id)>200 or char_length(coalesce(p_reason,''))>4000
    or octet_length(p_patch::text)>65536 then
    raise exception 'CHANGE_INPUT_TOO_LARGE' using errcode='22023';
  end if;
  if (p_patch?'proposed_start_at')<>(p_patch?'proposed_end_at') then
    raise exception 'AGREEMENT_CALENDAR_INTERVAL_INVALID' using errcode='22023';
  end if;
  perform 1 from public.needs where id=(select ag.need_id from public.agreements ag
    where ag.id=p_agreement_id and v_uid in (ag.requester_account_id,ag.worker_account_id)) for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND_OR_FORBIDDEN' using errcode='P0002'; end if;
  select * into v_agreement from public.agreements where id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  if v_uid not in (v_agreement.requester_account_id,v_agreement.worker_account_id) then
    raise exception 'NOT_PARTY' using errcode='42501';
  end if;

  select * into v_existing from public.agreement_change_proposals
   where agreement_id=p_agreement_id and proposed_by_account_id=v_uid and client_request_id=p_client_request_id;
  if found then
    if v_existing.base_version is distinct from p_expected_version then
      raise exception 'CHANGE_REQUEST_ID_REUSED' using errcode='22023';
    end if;
  else
    if v_agreement.status <> 'CONFIRMED' then raise exception 'AGREEMENT_NOT_ACTIVE' using errcode='P0001'; end if;
    if v_agreement.current_version <> p_expected_version then raise exception 'VERSION_CONFLICT' using errcode='P0001'; end if;
  end if;
  -- Preserve the command identity, but never reconstruct a deleted base from
  -- a new patch or return a false success for a changed replay payload.
  IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='AGREEMENT_CORE' AND agreement_id=p_agreement_id) THEN
    RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';
  END IF;
  -- A replay uses the original immutable base even after another change or
  -- terminal transition. This never writes or reopens the Agreement.
  select * into v_current from public.agreement_versions
   where agreement_id=p_agreement_id and version=p_expected_version;
  if not found then raise exception 'AGREEMENT_VERSION_NOT_FOUND' using errcode='P0002'; end if;
  v_terms := v_current.terms || p_patch;

  -- Match the existing positive int4 price_rsd and non-null text scope owner.
  -- No additional monetary, reason-length or scope-length policy is invented.
  if jsonb_typeof(v_terms->'price_rsd') is distinct from 'number' then
    raise exception 'INVALID_PRICE' using errcode='22023';
  end if;
  if (v_terms->>'price_rsd')::numeric <= 0 or (v_terms->>'price_rsd')::numeric > 2147483647
     or trunc((v_terms->>'price_rsd')::numeric) <> (v_terms->>'price_rsd')::numeric then
    raise exception 'INVALID_PRICE' using errcode='22023';
  end if;
  if (p_patch?'scope_note' and jsonb_typeof(p_patch->'scope_note') is distinct from 'string')
    or (coalesce(v_terms->'scope_note','null'::jsonb)<>'null'::jsonb and jsonb_typeof(v_terms->'scope_note') is distinct from 'string')
    or char_length(v_terms->>'scope_note')>4000 then
    raise exception 'CHANGE_SCOPE_INVALID' using errcode='22023';
  end if;
  if v_terms ? 'currency' and (jsonb_typeof(v_terms->'currency') is distinct from 'string'
     or v_terms->>'currency' is distinct from 'RSD') then
    raise exception 'CHANGE_CURRENCY_INVALID' using errcode='22023';
  end if;
  select starts_at,ends_at into v_start,v_end from private.agreement_calendar_interval(v_terms);

  if v_existing.id is not null then
    select starts_at,ends_at into v_old_start,v_old_end
      from private.agreement_calendar_interval(v_existing.proposed_terms);
    if (v_terms-array['proposed_start_at','proposed_end_at','currency'])
         is distinct from (v_existing.proposed_terms-array['proposed_start_at','proposed_end_at','currency'])
       or coalesce(v_existing.proposed_terms->>'currency','RSD') <> 'RSD'
       or (v_existing.proposed_terms ? 'currency' and jsonb_typeof(v_existing.proposed_terms->'currency') is distinct from 'string')
       or v_start is distinct from v_old_start or v_end is distinct from v_old_end
       or nullif(btrim(p_reason),'') is distinct from v_existing.reason then
      raise exception 'CHANGE_REQUEST_ID_REUSED' using errcode='22023';
    end if;
    return v_existing.id;
  end if;

  -- A new monetary proposal must have a known accepted unit. Old replay
  -- receipts returned above; rejection/withdrawal remains independently valid.
  if coalesce(v_current.terms->>'priceBasis','') not in ('TOTAL','HOURLY') then
    raise exception 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED' using errcode='PT409';
  end if;
  if jsonb_typeof(v_current.terms->'covered_slots') is distinct from 'number'
     or (v_current.terms->>'covered_slots')::numeric not between 1 and 50
     or trunc((v_current.terms->>'covered_slots')::numeric)<>(v_current.terms->>'covered_slots')::numeric then
    raise exception 'CHANGE_TERMS_INVALID' using errcode='22023';
  end if;

  if not exists(select 1 from public.agreement_execution ex where ex.agreement_id=v_agreement.id
    and ex.agreement_version=v_agreement.current_version and ex.state='CONFIRMED' and ex.worker_marked_done_at is null) then
    raise exception 'AGREEMENT_CHANGE_AFTER_WORK_DONE' using errcode='P0001';
  end if;

  if exists(select 1 from public.agreement_change_proposals where agreement_id=v_agreement.id and status='PENDING') then
    raise exception 'AGREEMENT_CHANGE_PENDING' using errcode='P0001';
  end if;
  v_hash := encode(extensions.digest(convert_to(v_terms::text,'UTF8'),'sha256'),'hex');
  insert into public.agreement_change_proposals(
    agreement_id,base_version,proposed_terms,content_hash,reason,client_request_id,proposed_by_account_id
  ) values (
    p_agreement_id,v_agreement.current_version,v_terms,v_hash,nullif(btrim(p_reason),''),p_client_request_id,v_uid
  ) returning id into v_id;
  perform private.emit_event(
    case when v_uid=v_agreement.requester_account_id then v_agreement.worker_account_id else v_agreement.requester_account_id end,
    case when v_uid=v_agreement.requester_account_id then 'WORKER' else 'REQUESTER' end,
    'AGREEMENT_CHANGE_PROPOSED','AGREEMENT',v_agreement.id,v_agreement.current_version,
    'Predložena je izmena Dogovora','Pogledajte predlog i odgovorite u Dogovoru.',
    'agreement_change_proposed:'||v_id::text,'NORMAL',jsonb_build_object('proposal_id',v_id)
  );
  return v_id;
end;
$function$;



CREATE OR REPLACE FUNCTION public.rpc_submit_response_with_scope_v2(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_location_ready boolean := false;
  u uuid := auth.uid();
  n public.needs;
  v_profile public.app_profiles;
  v_resp public.marketplace_responses;
  v_command private.response_submit_commands;
  v_match jsonb;
  v_content_hash text;
  v_capacity jsonb;
  v_request_hash text;
  v_result jsonb;
  v_version integer;
  v_selected_slots integer := 0;
  v_remaining_slots integer := 0;
begin
  if u is null then
    raise exception using errcode='42501', message='AUTH_REQUIRED';
  end if;

  if p_client_request_id is null
     or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception using errcode='22023', message='INVALID_CLIENT_REQUEST_ID';
  end if;

  -- Contacts are exchanged after the Agreement, never in an application note.
  if private.text_has_contact_v1(p_scope_note) then
    raise exception using errcode='22023', message='APPLICATION_NOTE_CONTACT';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(u::text || ':' || p_client_request_id, 7241)
  );

  -- Bind only the semantic client command. Server-derived profile/Need snapshot
  -- intentionally does not enter the request hash, so a retry after a committed
  -- response replays the exact first result even if current context later moves.
  v_request_hash := encode(sha256(convert_to((jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_need_revision,
    'workerProfileId', p_worker_profile_id,
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(p_scope_note, '')
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END || CASE WHEN p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('expectedCapacityRevision',p_expected_capacity_revision) END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');

  select * into v_command
    from private.response_submit_commands c
   where c.worker_account_id = u
     and c.client_request_id = p_client_request_id;

  if found then
    if v_command.request_hash <> v_request_hash then
      raise exception using errcode='22023', message='IDEMPOTENCY_KEY_REUSED';
    end if;
    IF EXISTS(SELECT 1 FROM public.agreements a JOIN private.retention_jobs j
     ON j.agreement_id=a.id AND j.dataset='AGREEMENT_CORE' WHERE a.selected_response_id=v_command.response_id) THEN
      RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';
    END IF;
    return v_command.result || jsonb_build_object('idempotentReplay', true);
  end if;

  -- Shared mutation lock order remains Need first.
  select * into n
    from public.needs
   where id = p_need_id
   for update;

  if not found then
    raise exception using errcode='P0002', message='NEED_NOT_FOUND';
  end if;

  if not private.accounts_same_world(n.requester_account_id, u) then
    raise exception using errcode='P0002', message='NEED_NOT_FOUND';
  end if;

  select * into v_command
    from private.response_submit_commands c
   where c.worker_account_id = u
     and c.client_request_id = p_client_request_id
   for update;

  if found then
    if v_command.request_hash <> v_request_hash then
      raise exception using errcode='22023', message='IDEMPOTENCY_KEY_REUSED';
    end if;
    IF EXISTS(SELECT 1 FROM public.agreements a JOIN private.retention_jobs j
     ON j.agreement_id=a.id AND j.dataset='AGREEMENT_CORE' WHERE a.selected_response_id=v_command.response_id) THEN
      RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';
    END IF;
    return v_command.result || jsonb_build_object('idempotentReplay', true);
  end if;

  if n.status not in ('PUBLISHED','SELECTION') then
    raise exception using errcode='22023', message='NEED_NOT_OPEN';
  end if;

  if n.requester_account_id = u then
    raise exception using errcode='42501', message='OWN_NEED';
  end if;

  -- Owner decision 2026-11-20: a withdrawn application is final for this task. The newest sent application
  -- decides, the same row rpc_get_my_task_relations shows; a replay of an earlier command already returned above.
  if (select r.status from public.marketplace_responses r
       where r.need_id = p_need_id and r.worker_account_id = u and r.status <> 'DRAFT'
       order by r.created_at desc, r.id desc limit 1) = 'WITHDRAWN' then
    raise exception using errcode='P0001', message='APPLICATION_WITHDRAWN_FINAL',
      hint='Povukli ste prijavu za ovaj zadatak. Ponovna prijava nije moguća.';
  end if;

  -- O-31 (owner, 06.12.2026): a cancelled Dogovor is final for this worker on this task, as a withdrawal is (owner, 20.11.2026).
  -- rpc_cancel_agreement returns the chosen application to NOT_SELECTED, so without this a new application could be sent and chosen.
  if exists (select 1 from public.agreements a
              where a.need_id = p_need_id and a.worker_account_id = u and a.status = 'CANCELLED') then
    raise exception using errcode='P0001', message='AGREEMENT_CANCELLED_FINAL',
      hint='Saradnja na ovom zadatku je otkazana. Ponovna prijava nije moguća.';
  end if;

  -- New work uses the same actual task-time boundary as search/dispatch.
  -- Replay already returned above; evaluate after the Need lock was acquired.
  if not private.need_search_time_admitted_v1(n.id,clock_timestamp()) then
    raise exception 'NEED_EXECUTION_WINDOW_EXPIRED' using errcode='PT409',
      hint='Vreme za ovaj zadatak je isteklo.';
  end if;

  if n.revision is distinct from p_need_revision then
    raise exception using errcode='P0001', message='STALE_REVIEW_REQUIRED';
  end if;

  -- Lock the current Worker profile after the Need. ACTIVE alone is not enough
  -- for legacy rows: P0C-02 rechecks the exact RU-1 minimum readiness facts.
  select * into v_profile
    from public.app_profiles p
   where p.id = p_worker_profile_id
   for update;

  if not found
     or v_profile.account_id <> u
     or v_profile.kind <> 'WORKER' then
    raise exception using errcode='42501', message='PROFILE_NOT_OWNED_BY_ACCOUNT';
  end if;

  IF v_profile.profile_status='ACTIVE'
    AND char_length(btrim(coalesce(v_profile.display_name,'')))>=2
 THEN
  -- An ACTIVE worker can have saved work areas without a legacy city.
  -- Read only the existing owned Save projection; invalid areas fail closed.
  v_location_ready := p_execution_scope='REMOTE' OR (p_execution_scope IS NULL AND n.execution_location_mode='REMOTE')
    OR char_length(btrim(coalesce(v_profile.city,''))) >= 2
    OR private.worker_remote_only_activation_ready_v1(v_profile.account_id,v_profile.skills) IS TRUE;
  IF v_location_ready IS NOT TRUE THEN
    BEGIN
      v_location_ready := jsonb_array_length(private.validate_worker_areas_v1(
        private.worker_saved_areas_v1(v_profile.account_id))) > 0;
    EXCEPTION WHEN SQLSTATE '22023' THEN
      v_location_ready := false;
    END;
  END IF;
  END IF;
  if v_profile.profile_status <> 'ACTIVE'
     or char_length(btrim(v_profile.display_name)) < 2
     or v_location_ready IS NOT TRUE
 then
    raise exception using errcode='P0001', message='WORKER_PROFILE_NOT_READY';
  end if;

  select coalesce(sum(s.covered_slots), 0)::integer
    into v_selected_slots
    from public.need_selections s
   where s.need_id = n.id
     and s.status = 'SELECTED';

  v_remaining_slots := greatest(0, n.required_slots - v_selected_slots);

  if v_remaining_slots < 1 then
    raise exception using errcode='P0001', message='NEED_FULL';
  end if;

  if p_covered_slots is null or p_covered_slots < 1 then
    raise exception using errcode='22023', message='INVALID_COVERED_SLOTS';
  end if;

  -- WPP01: people are committed per offer; the personal profile is not a team limit.
  -- Existing remaining-slot and pricing checks below remain authoritative.

  if p_covered_slots > v_remaining_slots then
    raise exception using
      errcode='22023',
      message='NEED_REMAINING_CAPACITY_EXCEEDED',
      detail=format('covered=%s,remaining=%s', p_covered_slots, v_remaining_slots);
  end if;

  perform private.assert_application_price_v5(n, p_covered_slots, p_price_rsd);

  if (p_proposed_start_at is null) <> (p_proposed_end_at is null)
     or (
       p_proposed_start_at is not null
       and p_proposed_end_at is not null
       and p_proposed_start_at >= p_proposed_end_at
     ) then
    raise exception using errcode='22023', message='INVALID_PROPOSED_INTERVAL';
  end if;

  if exists (
    select 1
      from public.marketplace_responses r
     where r.need_id = p_need_id
       and r.worker_account_id = u
       and (
         r.status = 'SELECTED'
         or exists (
           select 1
             from public.agreements a
            where a.selected_response_id = r.id
              and a.status in ('CONFIRMED','SUPERSEDED','COMPLETED')
         )
       )
  ) then
    raise exception using errcode='P0001', message='RESPONSE_ALREADY_SELECTED';
  end if;

  if p_proposed_start_at is null and n.schedule_kind='FIXED_WINDOW'
    and (n.starts_at is null or not isfinite(n.starts_at)
      or (n.ends_at is not null and (not isfinite(n.ends_at) or n.starts_at>=n.ends_at))) then
    raise exception 'NEED_FIXED_INTERVAL_INVALID' using errcode='22023';
  end if;
  -- Start-only appointment cannot accept a new offer after its start while lifecycle tick catches up.
  if n.schedule_kind='FIXED_WINDOW' and n.ends_at is null
     and n.starts_at is not null and n.starts_at<=statement_timestamp() then
    raise exception 'FIXED_WINDOW_START_PASSED' using errcode='22023';
  end if;
  v_match := private.match_detail_for_calendar_interval(p_need_id, p_worker_profile_id,
    coalesce(p_proposed_start_at,case when n.schedule_kind='FIXED_WINDOW' and n.ends_at is not null then n.starts_at end),
    coalesce(p_proposed_end_at,case when n.schedule_kind='FIXED_WINDOW' and n.ends_at is not null then n.ends_at end));
  if not coalesce((v_match->>'responseAllowed')::boolean, false) then
    raise exception using
      errcode='P0001',
      message='WORKER_NOT_ELIGIBLE',
      detail=coalesce((v_match->'hardBlockers')::text, '[]');
  end if;

  PERFORM private.assert_application_execution_scope_v1(n.id,u,n.execution_location_mode,(n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE')),p_execution_scope,v_match);
  select * into v_resp
    from public.marketplace_responses r
   where r.need_id = p_need_id
     and r.worker_account_id = u
     and r.status in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
   order by r.created_at desc
   limit 1
   for update;

  -- Content identity includes the server-derived self-declared capability/team
  -- snapshot. It is not public trust/verification and is never copied into the
  -- global public profile DTO.
  -- Preserve the existing profile/matching eligibility. This is a legal fact
  -- for the exact application and never adds a service, mode or work area.
  PERFORM private.closure_assert_open(u);
  PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||u::text,0));
  v_capacity := private.provider_service_capacity_snapshot_v1(u,n.category_id);
  IF v_capacity IS NOT NULL THEN
    IF (p_provider_capacity IS NOT NULL AND p_provider_capacity IS DISTINCT FROM v_capacity->>'capacity') OR (p_expected_capacity_revision IS NOT NULL AND p_expected_capacity_revision IS DISTINCT FROM (v_capacity->>'revision')::integer) THEN
      RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409';
    END IF;
  ELSE
    IF p_expected_capacity_revision IS NULL THEN RAISE EXCEPTION 'APPLICATION_PROVIDER_DECLARATION_REQUIRED' USING ERRCODE='22023'; END IF;
    IF p_expected_capacity_revision <> 0 THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409'; END IF;
    v_capacity := private.application_capacity_declare_v1(u,n.category_id,p_provider_capacity);
  END IF;
  v_content_hash := encode(sha256(convert_to((jsonb_build_object(
    'needRevision', n.revision,
    'pricingMode', n.mode,
    'applicationPriceBasis', (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
    'currency', 'RSD',
    'priceRsd', p_price_rsd,
    'coveredSlots', p_covered_slots,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(btrim(p_scope_note), ''),
    'snapshotSchema', 'APPLICATION_V1_SELF_DECLARED',
    'workerTeamCapacity', v_profile.team_capacity,
    'workerSkills', to_jsonb(v_profile.skills),
    'workerTools', '[]'::jsonb,
    'workerLicenses', to_jsonb(v_profile.licenses),
    'workerVehicles', '[]'::jsonb
  ) || CASE WHEN v_capacity IS NOT NULL THEN jsonb_build_object('providerCapacity',v_capacity) ELSE '{}'::jsonb END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');

  if v_resp.id is null then
    insert into public.marketplace_responses (
      need_id, worker_account_id, worker_profile_id, response_kind, status,
      submitted_against_need_revision, current_version, covered_slots,
      price_rsd, price_basis, proposed_start_at, proposed_end_at, scope_note, submitted_at
    ) values (
      p_need_id, u, p_worker_profile_id, 'OFFER', 'SUBMITTED', n.revision, 1,
      p_covered_slots, p_price_rsd, (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end), p_proposed_start_at, p_proposed_end_at,
      coalesce(p_scope_note, ''), statement_timestamp()
    )
    returning * into v_resp;
    v_version := 1;
  else
    v_version := v_resp.current_version + 1;
    update public.marketplace_responses
       set current_version = v_version,
           status = 'SUBMITTED',
           submitted_against_need_revision = n.revision,
           covered_slots = p_covered_slots,
           price_rsd = p_price_rsd,
           price_basis = (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
           proposed_start_at = p_proposed_start_at,
           proposed_end_at = p_proposed_end_at,
           scope_note = coalesce(p_scope_note, ''),
           submitted_at = statement_timestamp(),
           withdrawn_at = null
     where id = v_resp.id
     returning * into v_resp;
  end if;

  insert into public.marketplace_response_versions (
    response_id, version, need_revision, covered_slots, price_rsd, price_basis,
    proposed_start_at, proposed_end_at, scope_note, content_hash
  ) values (
    v_resp.id, v_version, n.revision, p_covered_slots, p_price_rsd, (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
    p_proposed_start_at, p_proposed_end_at, coalesce(p_scope_note, ''),
    v_content_hash
  );

  insert into private.response_application_snapshots (
    response_id, response_version, snapshot_schema,
    worker_profile_id, worker_team_capacity, covered_slots,
    need_required_slots, need_selected_slots_before_submit,
    need_remaining_slots_before_submit, pricing_mode, requester_price_rsd,
    worker_skills, worker_tools, worker_licenses, worker_vehicles, provider_capacity, provider_capacity_revision, provider_capacity_category_id, execution_scope
  ) values (
    v_resp.id, v_version, 'APPLICATION_V1_SELF_DECLARED',
    v_profile.id, v_profile.team_capacity, p_covered_slots,
    n.required_slots, v_selected_slots, v_remaining_slots,
    n.mode, n.requester_price_rsd,
    v_profile.skills, '{}'::text[], v_profile.licenses, '{}'::text[], v_capacity->>'capacity', (v_capacity->>'revision')::integer,(v_capacity->>'categoryId')::uuid, p_execution_scope
  );

  update public.opportunity_deliveries
     set status = 'RESPONDED',
         responded_at = statement_timestamp()
   where need_id = p_need_id
     and need_revision = n.revision
     and worker_account_id = u
     and status in ('READY','SEEN');

  v_result := jsonb_build_object(
    'responseId', v_resp.id,
    'applicationId', v_resp.id,
    'version', v_version,
    'needRevision', n.revision,
    'contentHash', v_content_hash,
    'status', v_resp.status,
    'pricingMode', n.mode,
    'applicationPriceBasis', (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
    'currency', 'RSD',
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'snapshotSchema', 'APPLICATION_V1_SELF_DECLARED',
    'providerCapacity', v_capacity,
    'authoritative', true,
    'idempotentReplay', false
  ) || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END;

  insert into private.response_submit_commands (
    worker_account_id, client_request_id, request_hash,
    response_id, response_version, result
  ) values (
    u, p_client_request_id, v_request_hash,
    v_resp.id, v_version, v_result
  );

  -- PRE-V3: persisted version trigger owns Application semantic events.

  return v_result;
end;
$function$;



CREATE OR REPLACE FUNCTION public.rpc_read_response_submit_result_with_scope_v2(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  v_request_hash text;
  v_command private.response_submit_commands%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if p_client_request_id is null or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023';
  end if;
  -- The exact submit command hash, without reading today's task or profile.
  -- This owner-only receipt lookup never attempts the uncertain write again.
  v_request_hash := encode(sha256(convert_to((jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_need_revision,
    'workerProfileId', p_worker_profile_id,
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(p_scope_note, '')
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END || CASE WHEN p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('expectedCapacityRevision',p_expected_capacity_revision) END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');
  select * into v_command from private.response_submit_commands
    where worker_account_id=u and client_request_id=p_client_request_id;
  if not found then
    return jsonb_build_object('found',false,'authoritative',true,'result',null);
  end if;
  if v_command.request_hash <> v_request_hash then
    raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
  end if;
    IF EXISTS(SELECT 1 FROM public.agreements a JOIN private.retention_jobs j
     ON j.agreement_id=a.id AND j.dataset='AGREEMENT_CORE' WHERE a.selected_response_id=v_command.response_id) THEN
      RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';
    END IF;
  return jsonb_build_object('found',true,'authoritative',true,
    'result',v_command.result||jsonb_build_object('idempotentReplay',true));
end;
$function$;



CREATE OR REPLACE FUNCTION public.rpc_get_agreement_workspace(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  select jsonb_build_object(
      'id', a.id,
      'currentVersion', a.current_version,
      'status', coalesce(ae.state, a.status),
      'agreementStatus', a.status,
      'title', n.title,
      'approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,
      'approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,
      'requiredSlots', n.required_slots,
      'startsAt', n.starts_at,
      'terms', av.terms,
      'requesterAccountId', a.requester_account_id,
      'workerAccountId', a.worker_account_id, 'requesterProfileId', a.requester_profile_id, 'workerProfileId', a.worker_profile_id,
      'requesterName', rp.display_name,
      'workerName', wp.display_name,
      'executionMode', ae.mode,
      'requesterDeadlineAt', ae.requester_deadline_at,
      'problemOpened', (ae.problem_opened_at is not null),
      'myPhoneShared', exists (
        select 1 from public.access_grants g
         where g.agreement_id = a.id
           and g.channel = 'PHONE'
           and g.granted_by_account_id = v_uid
           and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at)
           and (g.expires_at is null or g.expires_at > statement_timestamp())
      ),
      -- Phone numbers are never shared; the key stays for compatible clients.
      'theirPhone', null::text,
      'needId', a.need_id,
      'applicationId', a.selected_response_id,
      'createdAt', a.created_at
    )
    into v_result
    from public.agreements a
    join public.agreement_versions av
      on av.agreement_id = a.id and av.version = a.current_version
    join public.needs n on n.id = a.need_id
    join public.app_profiles rp on rp.id = a.requester_profile_id
    join public.app_profiles wp on wp.id = a.worker_profile_id
    left join public.agreement_execution ae on ae.agreement_id = a.id
   where a.id = p_agreement_id
     and v_uid in (a.requester_account_id, a.worker_account_id);

  if v_result is null then
    raise exception 'AGREEMENT_NOT_FOUND_OR_FORBIDDEN' using errcode = 'P0002';
  end if;
  return private.retention_core_read_projection('AGREEMENT',v_result) || jsonb_build_object('actionState', private.agreement_action_state(p_agreement_id,v_uid));
end;
$function$;



CREATE OR REPLACE FUNCTION public.rpc_list_my_agreements_page(p_scope text DEFAULT 'ALL'::text, p_limit integer DEFAULT 30, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_items jsonb;
  v_restricted boolean;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 100 or (p_before_at is null) <> (p_before_id is null) then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if p_scope is null or p_scope not in ('ALL','ACTIVE','HISTORY') then
    raise exception 'INVALID_SCOPE' using errcode = '22023';
  end if;

  -- EX-04 S3 (RC-03): whether MY rating of a finished Dogovor is still due is part of the page, so the client never has to ask once per Dogovor. It is exactly the answer of
  -- rpc_get_my_agreement_review(...).eligible: no review of mine yet, my account is not under a closure restriction, and the Dogovor and its execution are COMPLETED.
  v_restricted := private.closure_account_restricted(v_uid);
  select coalesce(jsonb_agg(private.retention_core_read_projection('AGREEMENT',x.payload) order by x.created_at desc, x.id desc), '[]'::jsonb) into v_items
  from (
    select a.created_at, a.id,
      jsonb_build_object(
        'id', a.id, 'sortAt', a.created_at,
        'currentVersion', a.current_version,
        'status', coalesce(ae.state, a.status),
        'agreementStatus', a.status,
        'title', n.title,
        'approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,
        'approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,
        'requiredSlots', n.required_slots,
        'startsAt', n.starts_at,
        'terms', av.terms,
        'requesterAccountId', a.requester_account_id,
        'workerAccountId', a.worker_account_id, 'requesterProfileId', a.requester_profile_id, 'workerProfileId', a.worker_profile_id,
        'requesterName', rp.display_name,
        'workerName', wp.display_name,
        'executionMode', ae.mode,
        'requesterDeadlineAt', ae.requester_deadline_at,
        'problemOpened', (ae.problem_opened_at is not null),
        'myPhoneShared', exists (
          select 1 from public.access_grants g
           where g.agreement_id = a.id and g.channel = 'PHONE' and g.granted_by_account_id = v_uid
             and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at) and (g.expires_at is null or g.expires_at > statement_timestamp())),
        'theirPhone', case
          when a.status = 'CONFIRMED' and exists (
            select 1 from public.access_grants g
             where g.agreement_id = a.id and g.channel = 'PHONE' and g.granted_to_account_id = v_uid
               and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at) and (g.expires_at is null or g.expires_at > statement_timestamp())
          ) then (
            select nullif(btrim(acc.phone), '') from public.app_accounts acc
             where acc.id = case when v_uid = a.requester_account_id then a.worker_account_id else a.requester_account_id end)
          else null
        end,
        'pendingChange', (
          select jsonb_build_object('id', c.id, 'proposedByMe', c.proposed_by_account_id = v_uid, 'createdAt', c.created_at)
            from public.agreement_change_proposals c
           where c.agreement_id = a.id and c.status = 'PENDING' and a.status = 'CONFIRMED'
           order by c.created_at desc, c.id desc
           limit 1),
        'createdAt', a.created_at,
        'ratingDue', coalesce(a.status = 'COMPLETED' and ae.state = 'COMPLETED' and not v_restricted
          and statement_timestamp()<private.agreement_review_deadline_v1(a.id)
          and not exists (select 1 from private.agreement_reviews rv where rv.agreement_id = a.id and rv.reviewer_account_id = v_uid), false)
      ) as payload
    from public.agreements a
    join public.agreement_versions av on av.agreement_id = a.id and av.version = a.current_version
    join public.needs n on n.id = a.need_id
    join public.app_profiles rp on rp.id = a.requester_profile_id
    join public.app_profiles wp on wp.id = a.worker_profile_id
    left join public.agreement_execution ae on ae.agreement_id = a.id
    where v_uid in (a.requester_account_id, a.worker_account_id)
      and (p_scope = 'ALL' or (p_scope = 'ACTIVE') = (coalesce(ae.state, a.status) in ('CONFIRMED','AWAITING_REQUESTER')))
      and (p_before_at is null or (a.created_at, a.id) < (p_before_at, p_before_id))
    order by a.created_at desc, a.id desc
    limit p_limit + 1
  ) x;

  return jsonb_build_object(
    'items', case when jsonb_array_length(v_items) > p_limit then v_items - p_limit else v_items end,
    'hasMore', jsonb_array_length(v_items) > p_limit,
    'asOf', statement_timestamp());
end
$function$;



CREATE OR REPLACE FUNCTION public.rpc_list_my_agreement_groups_page(p_view jsonb, p_limit integer DEFAULT 20, p_cursor jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_uid uuid:=auth.uid();
  v_now timestamptz:=statement_timestamp();
  v_view_at timestamptz;
  v_today date;
  v_week_end date;
  v_section text;
  v_role text;
  v_outcome text;
  v_confirmation boolean;
  v_words text[];
  v_need_id uuid;
  v_before_at timestamptz;
  v_before_id uuid;
  v_before_role text;
  v_before_rank integer;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
  IF private.closure_account_restricted(v_uid) THEN RAISE EXCEPTION 'ACCOUNT_CLOSING' USING errcode='42501'; END IF;
  IF p_limit IS NULL OR p_limit<1 OR p_limit>30 THEN RAISE EXCEPTION 'INVALID_PAGE' USING errcode='22023'; END IF;
  IF p_view IS NULL OR jsonb_typeof(p_view)<>'object'
    OR p_view-ARRAY['section','role','outcome','confirmationOnly','query','needId']<>'{}'::jsonb
    OR NOT (p_view ?& ARRAY['section','role','outcome','confirmationOnly','query'])
    OR jsonb_typeof(p_view->'section')<>'string' OR jsonb_typeof(p_view->'role')<>'string' OR jsonb_typeof(p_view->'outcome')<>'string'
    OR p_view->>'section' NOT IN ('active','history') OR p_view->>'role' NOT IN ('all','narucilac','uskocer')
    OR p_view->>'outcome' NOT IN ('all','completed','cancelled')
    OR jsonb_typeof(p_view->'confirmationOnly')<>'boolean' OR jsonb_typeof(p_view->'query')<>'string'
    OR length(p_view->>'query')>480
    OR (p_view ? 'needId' AND (jsonb_typeof(p_view->'needId')<>'string'
      OR p_view->>'needId' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'))
    OR p_view->>'query'<>private.agreement_list_search_v1(p_view->>'query') THEN
    RAISE EXCEPTION 'INVALID_VIEW' USING errcode='22023';
  END IF;
  v_section:=p_view->>'section'; v_role:=p_view->>'role'; v_outcome:=p_view->>'outcome';
  v_confirmation:=(p_view->>'confirmationOnly')::boolean;
  IF (v_section='active' AND v_outcome<>'all') OR (v_section='history' AND v_confirmation) THEN
    RAISE EXCEPTION 'INVALID_VIEW' USING errcode='22023';
  END IF;
  v_words:=string_to_array(p_view->>'query',' ');
  IF p_view ? 'needId' THEN v_need_id:=(p_view->>'needId')::uuid; END IF;
  v_view_at:=v_now;
  IF p_cursor IS NOT NULL THEN
    IF jsonb_typeof(p_cursor)<>'object'
      OR p_cursor-ARRAY['rank','at','id','role','viewAt','view']<>'{}'::jsonb
      OR NOT (p_cursor ?& ARRAY['rank','at','id','role','viewAt','view'])
      OR p_cursor->'view'<>p_view OR jsonb_typeof(p_cursor->'rank')<>'number'
      OR jsonb_typeof(p_cursor->'id')<>'string' OR jsonb_typeof(p_cursor->'role')<>'string'
      OR p_cursor->>'rank' !~ '^[0-6]$' OR p_cursor->>'role' NOT IN ('narucilac','uskocer')
      OR p_cursor->>'id' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      OR private.agreement_list_instant_v1(p_cursor->>'at') IS NULL
      OR private.agreement_list_instant_v1(p_cursor->>'viewAt') IS NULL THEN
      RAISE EXCEPTION 'INVALID_PAGE' USING errcode='22023';
    END IF;
    v_view_at:=private.agreement_list_instant_v1(p_cursor->>'viewAt');
    v_before_at:=private.agreement_list_instant_v1(p_cursor->>'at');
    v_before_id:=(p_cursor->>'id')::uuid; v_before_role:=p_cursor->>'role'; v_before_rank:=(p_cursor->>'rank')::integer;
    IF v_view_at>v_now OR (v_section='history' AND v_before_rank<>0) THEN
      RAISE EXCEPTION 'INVALID_PAGE' USING errcode='22023';
    END IF;
  END IF;
  -- View time freezes day ordering through this cursor walk. Authorization and
  -- review eligibility always use the current statement, never this client value.
  v_today:=(v_view_at AT TIME ZONE 'Europe/Belgrade')::date;
  v_week_end:=v_today+(7-extract(isodow FROM v_today)::integer);

  WITH owned AS MATERIALIZED (
    SELECT a.id,a.need_id,a.selected_response_id,a.current_version,a.status AS agreement_status,a.created_at,
      a.requester_account_id,a.worker_account_id,a.requester_profile_id,a.worker_profile_id,
      CASE WHEN a.requester_account_id=v_uid THEN 'narucilac' ELSE 'uskocer' END AS mine_role
    FROM public.agreements a
    WHERE (a.requester_account_id=v_uid OR a.worker_account_id=v_uid)
      AND (v_need_id IS NULL OR a.need_id=v_need_id)
  ), facts AS MATERIALIZED (
    SELECT a.*,av.terms,
      CASE WHEN av.terms->>'adapterVersion'='R53_AGREEMENT_CORE_COMPLETED_V1' AND av.terms->>'retentionState'='EXPIRED' THEN 'Završen Dogovor' ELSE n.title END AS title,
      CASE WHEN av.terms->>'adapterVersion'='R53_AGREEMENT_CORE_COMPLETED_V1' AND av.terms->>'retentionState'='EXPIRED' THEN NULL ELSE n.approximate_area END AS approximate_area,
      CASE WHEN av.terms->>'adapterVersion'='R53_AGREEMENT_CORE_COMPLETED_V1' AND av.terms->>'retentionState'='EXPIRED' THEN NULL ELSE n.approximate_city END AS approximate_city,
      CASE WHEN av.terms->>'adapterVersion'='R53_AGREEMENT_CORE_COMPLETED_V1' AND av.terms->>'retentionState'='EXPIRED' THEN NULL ELSE n.required_slots END AS required_slots,
      CASE WHEN av.terms->>'adapterVersion'='R53_AGREEMENT_CORE_COMPLETED_V1' AND av.terms->>'retentionState'='EXPIRED' THEN NULL ELSE n.starts_at END AS starts_at,
      rp.display_name AS requester_name,wp.display_name AS worker_name,
      coalesce(ae.state,a.agreement_status) AS state,ae.mode,ae.requester_deadline_at,ae.problem_opened_at,
      change.id AS change_id,change.proposed_by_account_id,change.created_at AS change_at,
      coalesce(a.agreement_status='COMPLETED' AND ae.state='COMPLETED'
        AND v_now<private.agreement_review_deadline_v1(a.id)
        AND NOT EXISTS(SELECT 1 FROM private.agreement_reviews rv WHERE rv.agreement_id=a.id AND rv.reviewer_account_id=v_uid),false) AS rating_due,
      coalesce(private.agreement_list_instant_v1(av.terms->>'proposed_start_at'),
        private.agreement_list_instant_v1(av.terms->>'declared_start_at')) AS start_at,
      CASE WHEN private.agreement_list_instant_v1(av.terms->>'proposed_start_at')<private.agreement_list_instant_v1(av.terms->>'proposed_end_at')
        THEN private.agreement_list_instant_v1(av.terms->>'proposed_end_at') END AS end_at
    FROM owned a
    JOIN public.agreement_versions av ON av.agreement_id=a.id AND av.version=a.current_version
    JOIN public.needs n ON n.id=a.need_id
    JOIN public.app_profiles rp ON rp.id=a.requester_profile_id
    JOIN public.app_profiles wp ON wp.id=a.worker_profile_id
    LEFT JOIN public.agreement_execution ae ON ae.agreement_id=a.id
    LEFT JOIN LATERAL (SELECT c.id,c.proposed_by_account_id,c.created_at FROM public.agreement_change_proposals c
      WHERE c.agreement_id=a.id AND c.status='PENDING' AND a.agreement_status='CONFIRMED' ORDER BY c.created_at DESC,c.id DESC LIMIT 1) change ON true
  ), classified AS MATERIALIZED (
    SELECT f.*,state IN ('CONFIRMED','AWAITING_REQUESTER') OR rating_due AS active,
      state='AWAITING_REQUESTER' AND mine_role='narucilac' AS confirmation,
      (change_id IS NOT NULL AND proposed_by_account_id<>v_uid)
        OR (change_id IS NULL AND state='AWAITING_REQUESTER' AND mine_role='narucilac') OR rating_due AS attention,
      CASE WHEN (change_id IS NOT NULL AND proposed_by_account_id<>v_uid)
        OR (change_id IS NULL AND state='AWAITING_REQUESTER' AND mine_role='narucilac') OR rating_due THEN 0
        WHEN start_at IS NULL THEN 6
        WHEN start_at<=v_view_at AND v_view_at<end_at THEN 2
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date<v_today THEN 1
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date=v_today THEN 2
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date=v_today+1 THEN 3
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date<=v_week_end THEN 4 ELSE 5 END AS rank
    FROM facts f
  ), groups AS MATERIALIZED (
    SELECT need_id,mine_role,max(created_at) AS latest_at,bool_or(active) AS active,
      bool_or(active AND attention) AS attention,bool_or(confirmation) AS confirmation,
      bool_or(state IN ('COMPLETED','CANCELLED')) AS has_terminal,
      bool_or(state='COMPLETED') AS completed,bool_or(state='CANCELLED') AS cancelled
    FROM classified GROUP BY need_id,mine_role
  ), eligible AS MATERIALIZED (
    SELECT g.*,CASE WHEN v_section='active' THEN choice.rank ELSE 0 END AS sort_rank,
      CASE WHEN v_section='history' THEN g.latest_at
        ELSE coalesce(choice.start_at,'9999-12-31T23:59:59.999999Z'::timestamptz) END AS sort_at
    FROM groups g
    LEFT JOIN LATERAL (SELECT c.rank,c.start_at FROM classified c
      WHERE c.need_id=g.need_id AND c.mine_role=g.mine_role AND c.active
      ORDER BY c.rank,c.start_at NULLS LAST,c.created_at DESC,c.id DESC LIMIT 1) choice ON true
    WHERE (v_section='active')=g.active AND (v_role='all' OR v_role=g.mine_role)
      AND (NOT v_confirmation OR g.confirmation)
      AND (v_outcome='all' OR (v_outcome='completed' AND g.completed) OR (v_outcome='cancelled' AND g.cancelled))
      AND (p_view->>'query'='' OR EXISTS (
        SELECT 1 FROM classified c WHERE c.need_id=g.need_id AND c.mine_role=g.mine_role
          AND (v_outcome='all' OR (v_outcome='completed' AND c.state='COMPLETED') OR (v_outcome='cancelled' AND c.state='CANCELLED'))
          AND NOT EXISTS (SELECT 1 FROM unnest(v_words) word WHERE NOT EXISTS (
            SELECT 1 FROM unnest(string_to_array(private.agreement_list_search_v1(concat_ws(' ',c.title,
              coalesce(nullif(CASE WHEN c.mine_role='narucilac' THEN c.worker_name ELSE c.requester_name END,''),'Druga strana'),
              CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN 'Na daljinu' ELSE concat_ws(', ',c.approximate_area,c.approximate_city) END)),' ')) token
            WHERE starts_with(token,word)))))
  ), picked AS MATERIALIZED (
    SELECT e.* FROM eligible e
    WHERE p_cursor IS NULL
      OR (v_section='active' AND (e.sort_rank,e.sort_at,e.need_id,e.mine_role)>(v_before_rank,v_before_at,v_before_id,v_before_role))
      OR (v_section='history' AND (e.sort_at<v_before_at OR (e.sort_at=v_before_at AND (e.need_id,e.mine_role)>(v_before_id,v_before_role))))
    ORDER BY e.sort_rank,CASE WHEN v_section='active' THEN e.sort_at END,
      CASE WHEN v_section='history' THEN e.sort_at END DESC,e.need_id,e.mine_role LIMIT p_limit+1
  ), page AS MATERIALIZED (
    SELECT p.* FROM picked p ORDER BY p.sort_rank,CASE WHEN v_section='active' THEN p.sort_at END,
      CASE WHEN v_section='history' THEN p.sort_at END DESC,p.need_id,p.mine_role LIMIT p_limit
  ), payloads AS (
    SELECT p.*,jsonb_build_object('needId',p.need_id,'role',p.mine_role,'rank',p.sort_rank,
      'sortAt',to_char(p.sort_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'items',(SELECT jsonb_agg(private.retention_core_read_projection('AGREEMENT',jsonb_build_object(
        'id',c.id,'needId',c.need_id,'applicationId',c.selected_response_id,'sortAt',c.created_at,'createdAt',c.created_at,
        'currentVersion',c.current_version,'status',c.state,'agreementStatus',c.agreement_status,
        'title',c.title,'approximateArea', CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN NULL ELSE c.approximate_area END,'approximateCity', CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN NULL ELSE c.approximate_city END,
        'requiredSlots',c.required_slots,'startsAt',c.starts_at,'terms',c.terms,
        'requesterAccountId',c.requester_account_id,'workerAccountId',c.worker_account_id,
        'requesterProfileId',c.requester_profile_id,'workerProfileId',c.worker_profile_id,
        'requesterName',c.requester_name,'workerName',c.worker_name,
        'executionMode',c.mode,'requesterDeadlineAt',c.requester_deadline_at,'problemOpened',c.problem_opened_at IS NOT NULL,
        'ratingDue',c.rating_due,'pendingChange',CASE WHEN c.change_id IS NULL THEN NULL ELSE jsonb_build_object(
          'id',c.change_id,'proposedByMe',c.proposed_by_account_id=v_uid,'createdAt',c.change_at) END
      )) ORDER BY c.created_at DESC,c.id DESC) FROM classified c WHERE c.need_id=p.need_id AND c.mine_role=p.mine_role)) AS payload
    FROM page p
  )
  SELECT jsonb_build_object('view',p_view,'viewAt',v_view_at,'asOf',v_now,
    'groups',coalesce((SELECT jsonb_agg(payload ORDER BY sort_rank,CASE WHEN v_section='active' THEN sort_at END,
      CASE WHEN v_section='history' THEN sort_at END DESC,need_id,mine_role) FROM payloads),'[]'::jsonb),
    'hasMore',(SELECT count(*)>p_limit FROM picked),
    'counts',CASE WHEN p_cursor IS NULL THEN jsonb_build_object(
      'matching',(SELECT count(*) FROM eligible),'attention',(SELECT count(*) FROM eligible WHERE active AND attention),
      'confirmation',(SELECT count(*) FROM eligible WHERE confirmation),
      'active',(SELECT count(*) FROM groups WHERE active AND (v_role='all' OR mine_role=v_role)),
      'activeAttention',(SELECT count(*) FROM groups WHERE active AND attention AND (v_role='all' OR mine_role=v_role)),
      'history',(SELECT count(*) FROM groups WHERE NOT active AND (v_role='all' OR mine_role=v_role)),
      'hasAny',EXISTS(SELECT 1 FROM groups),'hasBothRoles',(SELECT count(DISTINCT mine_role)=2 FROM groups),
      'historyInActive',EXISTS(SELECT 1 FROM groups WHERE active AND has_terminal AND (v_role='all' OR mine_role=v_role))) END
  ) INTO v_result;
  RETURN v_result;
END;
$function$;



CREATE OR REPLACE FUNCTION public.rpc_list_my_applications_page(p_scope text DEFAULT 'ALL'::text, p_limit integer DEFAULT 30, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid, p_before_rank integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_items jsonb;
  v_counts jsonb;
  v_scope_rank integer;
begin
  if v_actor is null then raise exception using errcode = '42501', message = 'AUTH_REQUIRED'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 100
     or (p_before_at is null) <> (p_before_id is null) or (p_before_at is null) <> (p_before_rank is null)
     or (p_before_rank is not null and p_before_rank not in (0, 1, 2)) then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if p_scope is null or p_scope not in ('ALL','ATTENTION','ACTIVE','HISTORY') then
    raise exception 'INVALID_SCOPE' using errcode = '22023';
  end if;
  -- ATTENTION = what waits for the applicant (rank 0), ACTIVE = a still-open application (rank 1), HISTORY = the rest (rank 2): the three sections of the screen.
  v_scope_rank := case p_scope when 'ATTENTION' then 0 when 'ACTIVE' then 1 when 'HISTORY' then 2 end;
  if p_before_rank is not null and v_scope_rank is not null and p_before_rank <> v_scope_rank then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;

  -- EX-04 S2 (B10 Moje prijave). The order is the one rpc_list_my_applications() has always had: what waits for me first, then the open ones, then the rest, each
  -- newest submission first, the id as the last tie-breaker. The keyset carries all three values of that order (rank, sortAt, id), so a page boundary can fall anywhere,
  -- inside a tie or between two sections, and no application is skipped or repeated for a reason of the order itself.
  with own as materialized (
    select o.*, r.price_basis as application_price_basis, snap.pricing_mode as application_price_mode, snap.execution_scope
    from private.own_application_rows(v_actor) o
    join public.marketplace_responses r on r.id=o.application_id
    left join private.response_application_snapshots snap on snap.response_id=r.id and snap.response_version=r.current_version
  ), page as (
    select o.* from own o
    where (v_scope_rank is null or o.application_rank = v_scope_rank)
      and (p_before_at is null
           or o.application_rank > p_before_rank
           or (o.application_rank = p_before_rank and (o.sort_at < p_before_at or (o.sort_at = p_before_at and o.application_id > p_before_id))))
    order by o.application_rank, o.sort_at desc, o.application_id
    limit p_limit + 1
  )
  select
    (select coalesce(jsonb_agg(jsonb_build_object(
        'applicationId', p.application_id, 'id', p.application_id, 'sortAt', p.sort_at,
        'needId', p.need_id, 'needRevision', p.current_need_revision,
        'submittedNeedRevision', p.submitted_against_need_revision, 'version', p.current_version,
        'state', p.application_state, 'title', p.title, 'description', p.description,
        'approximateCity', nullif(btrim(p.approximate_city), ''), 'approximateArea', nullif(btrim(p.approximate_area), ''),
        'startsAt', p.starts_at, 'endsAt', p.ends_at, 'scheduleKind', p.schedule_kind,
        'executionLocationMode', p.execution_location_mode, 'taskTimezone', p.task_timezone,
        'priceMode', p.price_mode, 'priceBasis', p.price_basis, 'requiredSlots', p.required_slots,
        'priceRsd', p.price_rsd, 'applicationPriceBasis', p.application_price_basis,
        'applicationPriceMode', p.application_price_mode, 'executionScope', p.execution_scope, 'currency', 'RSD',
        'priceReviewRequired', p.application_price_basis is null and p.application_state='STALE_REVIEW_REQUIRED', 'coveredSlots', p.covered_slots,
        'scopeNote', coalesce(p.scope_note, ''), 'agreementId', p.agreement_id,
        'requiresStaleReview', p.application_state = 'STALE_REVIEW_REQUIRED',
        'attentionRequired', p.application_rank = 0,
        'canWithdraw',
          p.application_state in ('SUBMITTED','VIEWED','SHORTLISTED')
          and p.raw_response_status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
          and p.submitted_against_need_revision = p.current_need_revision
          and p.raw_need_status in ('PUBLISHED','SELECTION')
          and p.agreement_id is null,
        'submittedAt', p.submitted_at
      ) order by p.application_rank, p.sort_at desc, p.application_id), '[]'::jsonb) from page p),
    -- The four counts of the tabs ride with the first page; a later page does not pay for them again.
    case when p_before_at is null then (select jsonb_build_object(
        'total', count(*),
        'attention', count(*) filter (where o.application_rank = 0),
        'active', count(*) filter (where o.application_rank = 1),
        'finished', count(*) filter (where o.application_rank = 2)) from own o) end
  into v_items, v_counts;

  -- CAL01: boolean only, behind the existing owner-scoped reader; no foreign agreement details.
  select coalesce(jsonb_agg(private.retention_core_read_projection('APPLICATION',item || jsonb_build_object('calendarConflict',
    private.application_calendar_conflict_v1((item->>'applicationId')::uuid))) order by ord), '[]'::jsonb)
  into v_items from jsonb_array_elements(v_items) with ordinality as entries(item,ord);

  return jsonb_build_object(
    'items', case when jsonb_array_length(v_items) > p_limit then v_items - p_limit else v_items end,
    'hasMore', jsonb_array_length(v_items) > p_limit,
    'counts', v_counts,
    'asOf', statement_timestamp());
end
$function$;



CREATE OR REPLACE FUNCTION public.rpc_read_own_application_command_state_v1(p_response_id uuid, p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=auth.uid(); result jsonb;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 PERFORM private.closure_assert_open(u);
 SELECT jsonb_build_object('id',r.id,'need_id',r.need_id,'worker_account_id',r.worker_account_id,
  'current_version',r.current_version,'submitted_against_need_revision',r.submitted_against_need_revision,
  'status',r.status,'price_rsd',r.price_rsd,'price_basis',r.price_basis,'covered_slots',r.covered_slots,
  'scope_note',r.scope_note,'proposed_start_at',r.proposed_start_at,'proposed_end_at',r.proposed_end_at,
  'execution_scope',s.execution_scope) INTO result
 FROM public.marketplace_responses r LEFT JOIN private.response_application_snapshots s
  ON s.response_id=r.id AND s.response_version=r.current_version
 WHERE r.id=p_response_id AND r.need_id=p_need_id AND r.worker_account_id=u;
 RETURN private.retention_core_read_projection('APPLICATION_COMMAND',result);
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
 if m-ARRAY['needTerminal','legalConsent','agreementMessages','unfinishedUpload','agreementCore']-ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256']<>'{}'::jsonb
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


CREATE OR REPLACE FUNCTION private.retention_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE i integer;j jsonb;r jsonb;consent jsonb;agreements jsonb;uploads jsonb;core jsonb;deleted integer:=0;needs integer:=0;deferred integer:=0;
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
 uploads:=private.retention_upload_maintenance(p_batch);
 core:=private.retention_core_maintenance(p_batch);
 RETURN jsonb_build_object('deletedConversations',deleted,'deletedNeeds',needs,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code','storageCleanup','TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA','legalConsent',consent,'agreementMessages',agreements,'unfinishedUploads',uploads,'agreementCore',core);
END $function$;


CREATE OR REPLACE FUNCTION private.execute_retention_job(p_job_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare j private.retention_jobs;b jsonb;v jsonb;now_at timestamptz;code text;v_result jsonb;message_count integer:=0;account uuid;
begin
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=p_job_id AND dataset='AGREEMENT_CORE') THEN
  RETURN private.execute_core_retention_job(p_job_id,p_attempt_id);
 END IF;
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=p_job_id AND dataset='MEDIA_UPLOAD_UNFINISHED') THEN
  RETURN private.execute_upload_retention_job(p_job_id,p_attempt_id);
 END IF;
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


CREATE OR REPLACE FUNCTION public.rpc_get_retention_execution_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;n jsonb;l jsonb;g jsonb;u jsonb;c jsonb;s boolean;unsupported jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000';END IF;
 b:=private.retention_execution_binding();n:=private.retention_need_binding();l:=private.retention_legal_consent_binding();g:=private.retention_agreement_binding();u:=private.retention_upload_binding();c:=private.retention_core_binding();s:=coalesce(private.retention_ai_source_ready(),false);
 SELECT coalesce(jsonb_agg(code ORDER BY code),'[]'::jsonb) INTO unsupported FROM private.retention_data_classes
  WHERE active AND code NOT IN('AI_VOLATILE','NEED_PUBLIC','LEGAL_CONSENT','AGREEMENT_MESSAGES','MEDIA_OBJECTS','AGREEMENT_CORE');
 RETURN jsonb_build_object('engineVersion','R10_RETENTION_V6','executionAdmitted',s AND (b IS NOT NULL OR n IS NOT NULL OR l IS NOT NULL OR g IS NOT NULL OR u IS NOT NULL OR c IS NOT NULL),
  'policyVersion',b->>'policyVersion','datasets',jsonb_build_array(
   jsonb_build_object('dataset','AI_ABANDONED_UNBOUND','dataClass','AI_VOLATILE','action','DELETE','ready',s AND b IS NOT NULL,
    'reason',CASE WHEN b IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','NEED_TERMINAL_UNAGREED','dataClass','NEED_PUBLIC','action','DELETE','ready',s AND n IS NOT NULL,
    'reason',CASE WHEN n IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','LEGAL_CONSENT_CLOSED','dataClass','LEGAL_CONSENT','action','DELETE','ready',s AND l IS NOT NULL,
    'reason',CASE WHEN l IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','AGREEMENT_MESSAGES','dataClass','AGREEMENT_MESSAGES','action','REDACT_CONTENT_AND_DELETE_MEDIA',
    'scope','PROVEN_COMPLETED_ONLY','calendarYears',1,'calendarZone','UTC','ready',s AND g IS NOT NULL,
    'reason',CASE WHEN g IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','MEDIA_UPLOAD_UNFINISHED','dataClass','MEDIA_OBJECTS','action','DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT',
    'scope','PROCESSING_STAGED_ONLY','retentionSeconds',86400,'ready',s AND u IS NOT NULL,
    'reason',CASE WHEN u IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','AGREEMENT_CORE','dataClass','AGREEMENT_CORE','action','MINIMIZE_COMPLETED_PRESERVE_RECEIPTS',
    'scope','PROVEN_COMPLETED_ONLY','calendarYears',3,'calendarZone','UTC','ready',s AND c IS NOT NULL,
    'reason',CASE WHEN c IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END)),
  'unsupportedDataClasses',unsupported,'storageCleanup','TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA');
END $function$;


-- CORE changes the reviewed closure trigger body used by three existing AI
-- triggers. Refresh only those exact body pins. Every structural/ACL/event
-- check and the original closed final source-digest literal remains unchanged.
CREATE OR REPLACE FUNCTION private.retention_ai_source_ready()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select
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
 and private.closure_source_digest_v5()='b58700102e1b52a95ab29ff912073d34d31f6cf16b37807f4f277ca8d9cbb31c';
$function$;

CREATE OR REPLACE FUNCTION private.closure_source_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(private.closure_schema_digest_v5_139()||':'||private.closure_erasure_program_digest_v5()||':'||private.agreement_invalidation_surface_v1()||':'||private.agreement_voice_surface_v1()||':'||string_agg(signature||':'||md5(p.prosrc),E'\n' order by signature),'UTF8'),'sha256'),'hex')
 from unnest(array['private.retention_core_binding()','private.retention_core_candidate(uuid)','private.retention_core_blocker(jsonb)','private.retention_core_lock(uuid)','private.retention_core_relations()','private.retention_core_scope(text)','private.retention_core_patch(text,jsonb)','private.retention_core_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_core_job_admitted(jsonb)','private.retention_core_apply_row(uuid,text,tid,jsonb)','private.claim_core_retention_job(uuid)','private.execute_core_retention_job(uuid,uuid)','private.retention_core_maintenance(integer)','private.retention_core_subject(text,jsonb)','private.retention_core_row_fence()','private.retention_core_document(uuid)','private.retention_core_read_projection(text,jsonb)','private.closure_guard_owned_write()','private.safety_guard_interaction_write()','private.media_evidence_immutable_v5()','public.rpc_propose_agreement_change_v2(uuid,integer,jsonb,text,text)','public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)','public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)','public.rpc_get_agreement_workspace(uuid)','public.rpc_list_my_agreements_page(text,integer,timestamp with time zone,uuid)','public.rpc_list_my_agreement_groups_page(jsonb,integer,jsonb)','public.rpc_list_my_applications_page(text,integer,timestamp with time zone,uuid,integer)','public.rpc_read_own_application_command_state_v1(uuid,uuid)','private.retention_upload_binding()','private.retention_upload_document(text,uuid)','private.retention_upload_candidate(text,uuid)','private.retention_upload_blocker(jsonb)','private.retention_upload_lock(text,uuid)','private.retention_upload_retired(text,uuid)','private.retention_upload_project(text,jsonb)','private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_upload_row_fence()','private.retention_upload_apply_row(uuid)','private.claim_upload_retention_job(uuid)','private.execute_upload_retention_job(uuid,uuid)','private.retention_upload_maintenance(integer)','private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_upload_storage_delete_allowed(text,text,uuid)','private.media_asset_document(private.owned_media_assets)','public.rpc_claim_media_upload_service(uuid,text,uuid,uuid,text,integer,text)','public.rpc_stage_media_upload_service(uuid,uuid,uuid,text,integer,integer,integer)','public.rpc_dispatch_media_upload_service(uuid,uuid,uuid)','public.rpc_settle_media_upload_service(uuid,uuid,text,text)','public.rpc_complete_media_upload_service(uuid,uuid,text)','public.rpc_fail_media_upload_service(uuid,uuid,uuid)','public.rpc_cancel_media_upload(uuid,uuid)','public.rpc_discard_profile_avatar(uuid)','private.agreement_execution_cancelled_clock_v1()','private.agreement_cancellation_facts_v1(uuid)','private.retention_agreement_binding()','private.retention_agreement_candidate(uuid,uuid,uuid)','private.retention_agreement_lock(uuid,uuid,uuid)','private.retention_agreement_held(jsonb)','private.retention_agreement_assets(private.retention_jobs)','private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean)','private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_agreement_apply_row(uuid,regclass,uuid)','private.claim_agreement_retention_job(uuid)','private.execute_agreement_retention_job(uuid,uuid)','private.retention_agreement_maintenance(integer)','private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_delete_allowed(text,text,uuid)','private.ai_task_review_immutable()','private.claim_need_retention_job(uuid)','private.claim_retention_job(uuid)','private.dispatch_match_fact_capture_v1()','private.edge_worker_tick_v5(timestamp with time zone)','private.execute_need_retention_job(uuid,uuid)','private.execute_retention_job(uuid,uuid)','private.guard_ai_fact_schema()','private.guard_ai_fact_write()','private.guard_media_evidence_asset_v5()','private.guard_need_edit_base_marker()','private.guard_need_write()','private.guard_profile_write()','private.guard_remaining_search_close_fields()','private.guard_retention_ai_origin()','private.reject_need_publication_decision_mutation()','private.retention_assert_media_path_available(text)','private.retention_execution_binding()','private.retention_legal_consent_binding()','private.retention_legal_consent_maintenance(integer)','public.rpc_accept_legal_bundle(text)','public.rpc_accept_reviewed_legal_bundle(text,text,text)','private.closure_assert_open(uuid,uuid)','private.closure_account_key(uuid)','private.closure_account_restricted(uuid)','private.retention_maintenance(integer)','private.retention_need_account_held(uuid)','private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)','private.retention_need_binding()','private.retention_need_candidate(uuid,timestamp with time zone)','private.retention_need_conversation_held(uuid,uuid)','private.retention_need_conversations(uuid)','private.retention_need_ids(jsonb,text)','private.retention_need_media_exclusive(uuid,uuid)','private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_need_patch(text,jsonb,text)','private.retention_need_relations()','private.retention_need_row_blocker(private.retention_jobs,text,jsonb)','private.retention_need_scope(text)','private.retention_need_scope_snapshot(uuid,jsonb)','private.retention_need_terminal_clock()','private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)','private.retention_storage_path_retired(text)','private.retention_storage_write_fence()','private.set_updated_at()','public.rpc_ai_need_review_v2(uuid)','public.rpc_claim_retention_storage_action_service()','public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)','public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)','public.rpc_get_ai_confirmed_pin_state(uuid)','public.rpc_get_need_location_review(uuid)','public.rpc_get_retention_execution_status()','public.rpc_read_task(uuid)','public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)','rls_private.retention_need_source_visible(uuid)','private.data_export_descriptor(uuid,uuid)','private.data_export_lock(uuid,uuid,boolean)','private.data_export_maintenance(integer)','private.data_export_part_document(private.data_export_artifacts)','private.revoke_data_export_receipt(uuid,uuid)','public.rpc_authorize_data_export_download(uuid,uuid)','public.rpc_claim_data_export(uuid,uuid)','public.rpc_claim_data_export_cleanup(uuid,uuid)','public.rpc_complete_data_export(uuid,uuid,bigint,text)','public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)','public.rpc_confirm_data_export_download(uuid,uuid)','public.rpc_fail_data_export(uuid,uuid,text,boolean)','public.rpc_get_data_export_status()','public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)','public.rpc_renew_data_export_lease(uuid,uuid)','public.rpc_request_data_export(text)','public.rpc_resolve_data_export_download(uuid,uuid,uuid)','private.capture_agreement_media_v5(uuid,integer,boolean)','private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)',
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
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=305
$function$;


CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array['private.retention_core_binding()','private.retention_core_candidate(uuid)','private.retention_core_blocker(jsonb)','private.retention_core_lock(uuid)','private.retention_core_relations()','private.retention_core_scope(text)','private.retention_core_patch(text,jsonb)','private.retention_core_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_core_job_admitted(jsonb)','private.retention_core_apply_row(uuid,text,tid,jsonb)','private.claim_core_retention_job(uuid)','private.execute_core_retention_job(uuid,uuid)','private.retention_core_maintenance(integer)','private.retention_core_subject(text,jsonb)','private.retention_core_row_fence()','private.retention_core_document(uuid)','private.retention_core_read_projection(text,jsonb)','private.closure_guard_owned_write()','private.safety_guard_interaction_write()','private.media_evidence_immutable_v5()','public.rpc_propose_agreement_change_v2(uuid,integer,jsonb,text,text)','public.rpc_get_agreement_workspace(uuid)','public.rpc_list_my_agreements_page(text,integer,timestamp with time zone,uuid)','public.rpc_list_my_agreement_groups_page(jsonb,integer,jsonb)','public.rpc_list_my_applications_page(text,integer,timestamp with time zone,uuid,integer)','public.rpc_read_own_application_command_state_v1(uuid,uuid)','private.execute_retention_job(uuid,uuid)','private.retention_upload_binding()','private.retention_upload_document(text,uuid)','private.retention_upload_candidate(text,uuid)','private.retention_upload_blocker(jsonb)','private.retention_upload_lock(text,uuid)','private.retention_upload_retired(text,uuid)','private.retention_upload_project(text,jsonb)','private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_upload_row_fence()','private.retention_upload_apply_row(uuid)','private.claim_upload_retention_job(uuid)','private.execute_upload_retention_job(uuid,uuid)','private.retention_upload_maintenance(integer)','private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_upload_storage_delete_allowed(text,text,uuid)','private.agreement_photo_asset_guard_v5()','private.agreement_voice_asset_guard_v1()','private.agreement_photo_storage_guard_v5()','private.media_asset_document(private.owned_media_assets)','private.agreement_photo_document_v5(private.agreement_photo_uploads_v5)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','public.rpc_claim_media_upload_service(uuid,text,uuid,uuid,text,integer,text)','public.rpc_stage_media_upload_service(uuid,uuid,uuid,text,integer,integer,integer)','public.rpc_dispatch_media_upload_service(uuid,uuid,uuid)','public.rpc_settle_media_upload_service(uuid,uuid,text,text)','public.rpc_complete_media_upload_service(uuid,uuid,text)','public.rpc_fail_media_upload_service(uuid,uuid,uuid)','public.rpc_cancel_media_upload(uuid,uuid)','public.rpc_discard_profile_avatar(uuid)','public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','private.agreement_execution_cancelled_clock_v1()','private.agreement_cancellation_facts_v1(uuid)','private.retention_agreement_binding()','private.retention_agreement_candidate(uuid,uuid,uuid)','private.retention_agreement_lock(uuid,uuid,uuid)','private.retention_agreement_held(jsonb)','private.retention_agreement_assets(private.retention_jobs)','private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean)','private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_agreement_apply_row(uuid,regclass,uuid)','private.claim_agreement_retention_job(uuid)','private.execute_agreement_retention_job(uuid,uuid)','private.retention_agreement_maintenance(integer)','private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_delete_allowed(text,text,uuid)',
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


-- CORE expiry adds only its canonical projection to the two existing owned datasets.
-- No source_scope, private certificate, peer content or new dataset is exported.
-- Preserve explicit own-account export context for the Agreement retention successor.
-- Existing dataset identities and ownership filters stay unchanged. Only the
-- canonical version-matched cancellation clock is exported; unknown is NULL.
-- The source projection digest must be measured from this new source cohort.

CREATE OR REPLACE FUNCTION private.data_export_dataset_catalog()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select '[{"key":"account","fields":["activeMode","city","createdAt","email","fullName","id","phone"],"dataClass":"ACCOUNT_IDENTITY","ownershipFilter":"t.id=REQUEST_ACCOUNT"},{"key":"profiles","fields":["bio","city","displayName","headline","id","kind","operatingCountryCode","skills","status","dispatchEligibleSince","dispatchClockSource"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"calendar","fields":["agreementId","endsAt","startsAt","state"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"needs","fields":["countryCode","description","endsAt","executionMode","id","requiredSlots","revision","startsAt","status","timezone","title"],"dataClass":"NEED_PUBLIC","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"needPrivate","fields":["accessNotes","exactAddress","latitude","longitude","needId","resolvedPoints"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"},{"key":"responses","fields":["coveredSlots","createdAt","id","kind","message","needId","needRevision","priceRsd","scopeNote","status","coreRetention"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownQuestions","fields":["createdAt","id","needId","question","status"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.asker_account_id=REQUEST_ACCOUNT"},{"key":"ownAnswers","fields":["answer","createdAt","id","questionId","version"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.answered_by_account_id=REQUEST_ACCOUNT"},{"key":"agreements","fields":["createdAt","currentVersion","id","needId","status","cancelledAt","coreRetention"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT or t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementMessages","fields":["agreementId","body","createdAt","id","agreementVersion","assetIds","voiceAssetId"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"consent","fields":["acceptedAt","id","privacySha256","privacyVersion","termsSha256","termsVersion"],"dataClass":"LEGAL_CONSENT","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"notifications","fields":["body","channel","createdAt","id","readAt","role","state","title"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.recipient_user_id=REQUEST_ACCOUNT"},{"key":"aiMessages","fields":["content","conversationId","createdAt","id","pinEventRevision","role"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"mediaMetadata","fields":["bytesIncluded","createdAt","name"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.bucket_id=''profile-media'' and split_part(t.name,''/'',1)=REQUEST_ACCOUNT::text"},{"key":"exportRequests","fields":["completedAt","id","kind","requestedAt","status"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAudit","fields":["createdAt","entityId","entityType","eventType","id"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.actor_user_id=REQUEST_ACCOUNT"},{"key":"ownAgreementReviews","fields":["agreementId","createdAt","id","rating","tags","comment"],"dataClass":"AGREEMENT_REVIEWS","ownershipFilter":"t.reviewer_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"ownSafetyReports","fields":["agreementId","category","createdAt","id","narrative","needId","reason","status"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.reporter_account_id=REQUEST_ACCOUNT"},{"key":"ownBlocks","fields":["active","revision","targetAccountId","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.blocker_account_id=REQUEST_ACCOUNT"},{"key":"workerAiDrafts","fields":["conversationId","createdAt","profile","profileId","revision","safety","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiReviews","fields":["activate","conversationId","createdAt","id","profile","revision","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiReviews","fields":["conversationId","createdAt","draftId","draftRevision","id","privateFacts","publicFacts","responseDeadline"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiFacts","fields":["conversationId","facts","id"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"workerAiSaves","fields":["createdAt","reviewId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskReviewCommands","fields":["createdAt","needId","needRevision","reviewId","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaClassifications","fields":["createdAt","id","materiality","needId","needRevision","outcome","questionId","state","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaCommands","fields":["createdAt","questionId","status","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT"},{"key":"ownedMediaAssets","fields":["byteSize","bytesIncluded","conversationId","createdAt","height","id","profileId","scope","selected","state","width"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAdmission","fields":["admittedAt","retiredAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAllocations","fields":["allocatedMaximumMicrousd","createdAt","kind","measuredAudioBytes","measuredProviderCharge","measuredTranscriptChars","model","outputTokens","promptTokens","settledAt","settledMicrousd","settlementBasis","totalTokens","usageRecordedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureRequests","fields":["closedAt","id","preparedAt","requestedAt","revision","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureExecution","fields":["closedAt","requestId","requestedAt","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureActions","fields":["dispatchedAt","evidence","kind","state","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMessages","fields":["id","groupId","body","createdAt"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMemberships","fields":["groupId","agreementId","joinedAt","endedAt"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownLocationSnapshots","fields":["agreementId","agreementVersion","latitude","longitude","accuracyMeters","capturedAt","sharedAt"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and a.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownLocationCommands","fields":["agreementId","agreementVersion","kind","state","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"},{"key":"ownAcceptedTaskMedia","fields":["agreementId","agreementVersion","needId","needRevision","state","assets","capturedAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and a.requester_account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCases","fields":["id","caseNumber","channel","topic","title","desiredOutcome","context","status","revision","createdAt","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvents","fields":["id","caseId","sequence","kind","authorRole","body","decisionId","appealId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportDecisions","fields":["id","caseId","caseRevision","outcome","reasonCode","explanation","effect","evidenceIds","priorDecisionId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportAppeals","fields":["id","caseId","decisionId","status","decisionResultId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvidence","fields":["id","caseId","eventId","reference","createdAt","bytesIncluded"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.submitted_by_account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCommands","fields":["kind","state","caseId","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportReadMarkers","fields":["caseId","sequence","updatedAt"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementPhotos","fields":["id","agreementId","agreementVersion","messageId","state","width","height","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownErasureSteps","fields":["generation","ordinal","state","rowsChanged","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementVoice","fields":["id","agreementId","agreementVersion","messageId","state","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || private.closure_taxonomy_export_catalog_v1() || '[{"key":"needRequirements","fields":["needId","criticalConditions","handoff"],"dataClass":"NEED_PUBLIC","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownAgreementPersonalPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}]'::jsonb || '[{"key":"ownClassificationHints","fields":["conversationId","draftRevision","service","mode","ambiguityPrompt","reason","createdAt","consumedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownTaskPreEvaluations","fields":["reviewId","state","outcome","createdAt","settledAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownResponseDeclines","fields":["responseId","responseVersion","status","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownLocationMigrationPreimage","fields":["needId","capturedAt","confirmedAt","points"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT; points only when confirmedByAccountId=REQUEST_ACCOUNT"},{"key":"ownRetentionCursor","fields":["abandonedAt","conversationId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.scope_id=REQUEST_ACCOUNT and scope is not global"}]'::jsonb || '[{"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownApplicationCapacitySnapshots","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt","categoryId"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"r.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"aiPinPending","fields":["conversationId","locationRevision","changedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"aiPinResults","fields":["conversationId","locationRevision","assistantMessage","title","description","createdAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownGroupMedia","fields":["id","groupId","messageId","kind","state","width","height","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"dispatchMatchingFacts","fields":["revision","sourceKind","entityKey","recordedAt","deleted","payload"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.owner_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnPublications","fields":["needId","needRevision","publishedAt","audienceCompletedAt","distributionCompletedAt","stoppedAt","memberCount"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnMemberships","fields":["needId","needRevision","recordedAt","checkedAt","outcome","reasonCodes"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownRetentionJobs","fields":["id","needId","conversationId","agreementId","groupId","mediaAssetId","dataset","phase","status","dueAt","lastCode","createdAt","updatedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownRetentionStorageActions","fields":["id","jobId","assetId","state","createdAt","firstDispatchedAt","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb; $function$;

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
select 'responses' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'kind',t.response_kind,'status',t.status,'needRevision',t.submitted_against_need_revision,'priceRsd',t.price_rsd,'coveredSlots',t.covered_slots,'scopeNote',t.scope_note,'message',t.bounded_message,'createdAt',t.created_at) || CASE WHEN cr.document IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('priceRsd',NULL,'scopeNote','','message','') END || jsonb_build_object('coreRetention',cr.document) as value
 from public.marketplace_responses t left join lateral(select private.retention_core_document(a.id) document from public.agreements a where a.selected_response_id=t.id) cr on true
 where t.worker_account_id=p_account_id
union all
select 'ownQuestions' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'question',t.question_text,'status',t.status,'createdAt',t.created_at) as value from private.preselection_qa_questions t where t.asker_account_id=p_account_id
union all
select 'ownAnswers' as key,jsonb_build_object('id',t.id,'questionId',t.question_id,'version',t.answer_version,'answer',t.answer_text,'createdAt',t.created_at) as value from private.preselection_qa_answer_versions t where t.answered_by_account_id=p_account_id
union all
select 'agreements' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'status',t.status,'currentVersion',t.current_version,'createdAt',t.created_at,'cancelledAt',ex.cancelled_at,'coreRetention',private.retention_core_document(t.id)) as value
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
  'agreementId',t.agreement_id,'groupId',t.group_id,'mediaAssetId',t.media_asset_id,'dataset',t.dataset,'phase',t.phase,'status',t.status,'dueAt',t.due_at,'lastCode',t.last_code,'createdAt',t.created_at,'updatedAt',t.updated_at)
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


-- Exact private helper admission; no public/service execution grant is added.
REVOKE ALL ON FUNCTION private.retention_core_binding() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_binding() TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_candidate(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_candidate(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_blocker(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_blocker(jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_lock(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_lock(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_relations() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_relations() TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_scope(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_scope(text) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_patch(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_patch(text,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_mutation_allowed(oid,text,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_mutation_allowed(oid,text,jsonb,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_job_admitted(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_job_admitted(jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_apply_row(uuid,text,tid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_apply_row(uuid,text,tid,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.claim_core_retention_job(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.claim_core_retention_job(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.execute_core_retention_job(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.execute_core_retention_job(uuid,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_maintenance(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_maintenance(integer) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_subject(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_subject(text,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_row_fence() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_row_fence() TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_document(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_document(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_core_read_projection(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_core_read_projection(text,jsonb) TO postgres;
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.agreement_versions
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.agreement_change_proposals
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.agreement_execution
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.agreement_location_points
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.agreement_personal_periods
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.worker_calendar_events
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.access_grants
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.media_evidence_refs_v5
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.agreement_media_snapshots_v5
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.marketplace_responses
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON public.marketplace_response_versions
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.response_application_snapshots
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();
CREATE TRIGGER retention_core_source_fence BEFORE INSERT OR UPDATE OR DELETE ON private.response_submit_commands
FOR EACH ROW EXECUTE FUNCTION private.retention_core_row_fence();

-- Add one closed terminal receipt shape to the existing table. Every existing
-- MESSAGE admission validation/authorization uniqueness/claim constraint remains in force.
-- The existing opportunity producer is admitted only for its exact WORKER shape;
-- all common target/device/revision/deadline fields below remain mandatory.
ALTER TABLE public.notification_push_attempts
 DROP CONSTRAINT push_single_target_shape_v1,
 ADD CONSTRAINT push_single_target_shape_v1 CHECK (
 (single_target_admission IS NULL OR COALESCE(jsonb_typeof(single_target_admission) = 'object'::text AND single_target_admission ?& ARRAY['schema'::text, 'authorizationId'::text, 'recipientAccountId'::text, 'recipientRole'::text, 'eventId'::text, 'eventType'::text, 'deviceId'::text, 'deviceRevision'::text, 'boundSessionId'::text, 'expiresAt'::text, 'receiptDeadline'::text] AND (single_target_admission - ARRAY['schema'::text, 'authorizationId'::text, 'recipientAccountId'::text, 'recipientRole'::text, 'eventId'::text, 'eventType'::text, 'deviceId'::text, 'deviceRevision'::text, 'boundSessionId'::text, 'expiresAt'::text, 'receiptDeadline'::text]) = '{}'::jsonb AND (single_target_admission ->> 'schema'::text) = 'PUSH_SINGLE_TARGET_V1'::text AND (((single_target_admission ->> 'eventType'::text) = 'MESSAGE_RECEIVED'::text AND ((single_target_admission ->> 'recipientRole'::text) = ANY (ARRAY['REQUESTER'::text, 'WORKER'::text]))) OR ((single_target_admission ->> 'eventType'::text) = 'OPPORTUNITY_AVAILABLE'::text AND (single_target_admission ->> 'recipientRole'::text) = 'WORKER'::text)) AND jsonb_typeof(single_target_admission -> 'authorizationId'::text) = 'string'::text AND (single_target_admission ->> 'authorizationId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'recipientAccountId'::text) = 'string'::text AND (single_target_admission ->> 'recipientAccountId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'eventId'::text) = 'string'::text AND (single_target_admission ->> 'eventId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'deviceId'::text) = 'string'::text AND (single_target_admission ->> 'deviceId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'boundSessionId'::text) = 'string'::text AND (single_target_admission ->> 'boundSessionId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'deviceRevision'::text) = 'number'::text AND (single_target_admission ->> 'deviceRevision'::text) ~ '^[0-9]+$'::text AND jsonb_typeof(single_target_admission -> 'expiresAt'::text) = 'string'::text AND isfinite((single_target_admission ->> 'expiresAt'::text)::timestamp with time zone) AND jsonb_typeof(single_target_admission -> 'receiptDeadline'::text) = 'string'::text AND isfinite((single_target_admission ->> 'receiptDeadline'::text)::timestamp with time zone), false))
 OR (COALESCE(jsonb_typeof(single_target_admission)='object'
 AND single_target_admission ?& ARRAY['schema','authorizationId','inputSha256']
 AND(single_target_admission-ARRAY['schema','authorizationId','inputSha256'])='{}'::jsonb
 AND single_target_admission->>'schema'='PUSH_SINGLE_TARGET_RETIRED_V1'
 AND jsonb_typeof(single_target_admission->'authorizationId')='string'
 AND(single_target_admission->>'authorizationId')~'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
 AND jsonb_typeof(single_target_admission->'inputSha256')='string'
 AND(single_target_admission->>'inputSha256')~'^[0-9a-f]{64}$'
 AND single_target_authorization_id IS NOT NULL
 AND single_target_authorization_id::text=single_target_admission->>'authorizationId'
 AND single_target_claimed_at IS NOT NULL
 AND transport_state IN('PROVIDER_ACCEPTED','FINAL','UNKNOWN','SUPPRESSED')
 AND device_id IS NULL AND device_revision IS NULL AND provider_ticket_id IS NULL AND error_code IS NULL
 AND lease_id IS NULL AND lease_until IS NULL AND next_attempt_at IS NULL
 AND ticket_received_at IS NULL AND receipt_checked_at IS NULL AND last_claimed_at IS NULL
 AND rejected_ticket_ids='{}'::text[],false)));

-- The four age scans use server-created rows. No queue, timer or table is added.
CREATE INDEX retention_operational_audit_created_idx ON private.marketplace_audit_log(created_at,id)
 WHERE event_type IN('DATA_EXPORT_REQUESTED','DATA_EXPORT_PROCESSING','DATA_EXPORT_READY','DATA_EXPORT_ATTEMPT_FAILED','DATA_EXPORT_ARTIFACT_DELETED','DATA_EXPORT_CLEANUP_RETRY','DATA_EXPORT_EXPIRED','DATA_EXPORT_CANCELLED','DATA_EXPORT_REVOKED','DATA_EXPORT_DOWNLOAD_AUTHORIZED','RETENTION_JOB_CLAIMED','RETENTION_DELETE_COMPLETED','RETENTION_DELETE_DEFERRED','RETENTION_LEGAL_CONSENT_DELETED','ACCOUNT_BLOCKED','ACCOUNT_UNBLOCKED');
CREATE INDEX retention_operational_push_created_idx ON public.notification_push_attempts(created_at,id)
 WHERE transport_state IN('PROVIDER_ACCEPTED','FINAL','UNKNOWN','SUPPRESSED')
 AND(single_target_admission->>'schema') IS DISTINCT FROM 'PUSH_SINGLE_TARGET_RETIRED_V1';
CREATE INDEX retention_operational_delivery_created_idx ON public.notification_deliveries(created_at,id)
 WHERE channel='PUSH' AND(title<>'' OR body<>'');
CREATE INDEX retention_operational_access_created_idx ON private.support_operator_audit_v5(created_at,id)
 WHERE action IN('DETAIL_READ','MEDIA_READ','MARK_READ','INBOX_OPERATOR','INBOX_SAFETY');

-- Narrow successor to reviewed CORE844; no policy is activated by this source.
CREATE OR REPLACE FUNCTION private.retention_operational_binding(p_dataset text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;m jsonb;expected jsonb;k text;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 CASE p_dataset
 WHEN 'TECHNICAL_LOGS_30D' THEN k:='technicalLogs';expected:='{"schemaVersion":1,"adapterVersion":"R53_TECHNICAL_LOGS_V1","dataset":"TECHNICAL_LOGS_30D","dataClass":"AUDIT_SECURITY_LOGS","action":"DELETE_SETTLED_OPERATIONS","trigger":"SERVER_EVENT_CREATED_AT","scope":"SETTLED_EXPORT_RETENTION_EVENTS_ONLY","retentionSeconds":2592000}'::jsonb;
 WHEN 'NOTIFICATION_TECHNICAL_30D' THEN k:='notificationTechnical';expected:='{"schemaVersion":1,"adapterVersion":"R53_NOTIFICATION_TECHNICAL_V1","dataset":"NOTIFICATION_TECHNICAL_30D","dataClass":"NOTIFICATION_DELIVERY","action":"MINIMIZE_TERMINAL_TRANSPORT_PRESERVE_REPLAY","trigger":"SERVER_EVENT_CREATED_AT","scope":"PUSH_ONLY_TERMINAL_TRANSPORT","retentionSeconds":2592000}'::jsonb;
 WHEN 'SECURITY_LOGS_90D' THEN k:='securityLogs';expected:='{"schemaVersion":1,"adapterVersion":"R53_SECURITY_ACCESS_LOGS_V1","dataset":"SECURITY_LOGS_90D","dataClass":"AUDIT_SECURITY_LOGS","action":"DELETE_ACCESS_LOGS_PRESERVE_CASES","trigger":"SERVER_EVENT_CREATED_AT","scope":"OPERATOR_ACCESS_AND_BLOCK_EVENTS_ONLY","retentionSeconds":7776000}'::jsonb;
 ELSE RETURN NULL;END CASE;
 SELECT retention_execution->k INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF m IS DISTINCT FROM expected OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes
  WHERE code=expected->>'dataClass' AND active AND required)
  OR NOT EXISTS(SELECT 1 FROM private.retention_policy_rules
   WHERE policy_id=(b->>'policyId')::uuid AND data_class=expected->>'dataClass')
 THEN RETURN NULL;END IF;
 -- The existing content SHA covers these exact subordinate adapters as well as
 -- the unchanged fifteen approved data-class rules and active Privacy document.
 RETURN (b-'retentionSeconds')||expected;
END $function$;


CREATE OR REPLACE FUNCTION private.retention_operational_candidate(p_relation text,p_row jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE dataset text;kind text;op text:='DELETE';patch jsonb;created timestamptz;due timestamptz;
 owners uuid[]:=ARRAY[]::uuid[];actor uuid;subject uuid;seconds integer;v jsonb;
 d public.notification_deliveries;e public.user_activity_events;r public.data_export_requests;
 j private.retention_jobs;c private.support_cases_v5;pair private.account_blocks;admission jsonb;
BEGIN
 IF jsonb_typeof(p_row) IS DISTINCT FROM 'object' OR p_row->>'id' IS NULL
  OR NOT coalesce(pg_input_is_valid(p_row->>'created_at','timestamp with time zone'),false) THEN RETURN NULL;END IF;
 created:=(p_row->>'created_at')::timestamptz;
 IF NOT isfinite(created) OR created>clock_timestamp() THEN RETURN NULL;END IF;
 IF p_relation='private.marketplace_audit_log' THEN
  actor:=(p_row->>'actor_user_id')::uuid;subject:=(p_row->>'entity_id')::uuid;
  IF p_row->>'event_type' IN('DATA_EXPORT_REQUESTED','DATA_EXPORT_PROCESSING','DATA_EXPORT_READY','DATA_EXPORT_ATTEMPT_FAILED','DATA_EXPORT_ARTIFACT_DELETED','DATA_EXPORT_CLEANUP_RETRY','DATA_EXPORT_EXPIRED','DATA_EXPORT_CANCELLED','DATA_EXPORT_REVOKED','DATA_EXPORT_DOWNLOAD_AUTHORIZED') AND p_row->>'entity_type'='SYSTEM' AND subject IS NOT NULL THEN
   dataset:='TECHNICAL_LOGS_30D';kind:='EXPORT';seconds:=2592000;
   SELECT * INTO r FROM public.data_export_requests WHERE id=subject;
   IF FOUND THEN
    IF actor IS DISTINCT FROM r.account_id OR r.status NOT IN('CANCELLED','FAILED','EXPIRED')
     OR r.export_next_attempt_at IS NOT NULL THEN RETURN NULL;END IF;
    owners:=array_append(owners,r.account_id);
   END IF;
   -- A log is not the receipt or the physical cleanup authority. Keep it while
   -- even one producer/cleanup outcome still needs reconciliation.
   IF EXISTS(SELECT 1 FROM private.data_export_artifacts a WHERE a.receipt_id=subject
    AND(a.cleanup_deleted IS DISTINCT FROM true OR a.cleanup_lease_until>clock_timestamp()
     OR a.download_grant_expires_at>clock_timestamp())) THEN RETURN NULL;END IF;
   owners:=array_append(owners,actor);
  ELSIF p_row->>'event_type' IN('RETENTION_JOB_CLAIMED','RETENTION_DELETE_COMPLETED','RETENTION_DELETE_DEFERRED','RETENTION_LEGAL_CONSENT_DELETED') AND p_row->>'entity_type'='SYSTEM' THEN
   dataset:='TECHNICAL_LOGS_30D';kind:='RETENTION';seconds:=2592000;
   IF p_row->>'event_type'='RETENTION_LEGAL_CONSENT_DELETED' THEN
    IF subject IS NOT NULL OR actor IS NOT NULL THEN RETURN NULL;END IF;
   ELSE
    IF subject IS NULL OR actor IS NOT NULL THEN RETURN NULL;END IF;
    SELECT * INTO j FROM private.retention_jobs WHERE id=subject;
    IF FOUND THEN
     IF j.status<>'SUCCEEDED' OR j.mutation_certificate IS NOT NULL THEN RETURN NULL;END IF;
     owners:=array_append(owners,j.account_id);
    END IF;
    IF EXISTS(SELECT 1 FROM private.retention_storage_actions a WHERE a.job_id=subject AND a.state<>'VERIFIED')
    THEN RETURN NULL;END IF;
   END IF;
  ELSIF p_row->>'event_type' IN('ACCOUNT_BLOCKED','ACCOUNT_UNBLOCKED') AND p_row->>'entity_type'='ACCOUNT'
   AND actor IS NOT NULL AND subject IS NOT NULL AND actor<>subject THEN
   dataset:='SECURITY_LOGS_90D';kind:='BLOCK';seconds:=7776000;owners:=ARRAY[actor,subject];
   SELECT * INTO pair FROM private.account_blocks WHERE blocker_account_id=actor AND blocked_account_id=subject;
   -- Current block state and command receipts remain untouched. An unknown
   -- historical audit row is never treated as the only disposable authority.
   IF NOT FOUND OR p_row->>'entity_version' IS NULL OR pair.revision<(p_row->>'entity_version')::integer
    OR (p_row->>'entity_version')::integer<1 THEN RETURN NULL;END IF;
   IF EXISTS(SELECT 1 FROM private.safety_reports sr
    WHERE ((sr.reporter_account_id=actor AND sr.target_account_id=subject)
      OR(sr.reporter_account_id=subject AND sr.target_account_id=actor))
     AND(sr.status<>'RESOLVED' OR EXISTS(SELECT 1 FROM private.support_cases_v5 sc
      WHERE sc.safety_report_id=sr.id AND sc.status<>'CLOSED'))) THEN RETURN NULL;END IF;
  ELSE RETURN NULL;END IF;
 ELSIF p_relation='private.support_operator_audit_v5' THEN
  IF p_row->>'action' NOT IN('DETAIL_READ','MEDIA_READ','MARK_READ','INBOX_OPERATOR','INBOX_SAFETY') THEN RETURN NULL;END IF;
  dataset:='SECURITY_LOGS_90D';kind:='SUPPORT_ACCESS';seconds:=7776000;
  actor:=(p_row->>'actor_account_id')::uuid;subject:=(p_row->>'case_id')::uuid;owners:=ARRAY[actor];
  IF actor IS NULL OR ((p_row->>'action' IN('DETAIL_READ','MEDIA_READ','MARK_READ'))<>(subject IS NOT NULL)) THEN RETURN NULL;END IF;
  IF subject IS NOT NULL THEN
   SELECT * INTO c FROM private.support_cases_v5 WHERE id=subject;
   IF NOT FOUND OR (NOT c.ordinary AND c.status<>'CLOSED') THEN RETURN NULL;END IF;
   owners:=array_append(owners,c.account_id);
  END IF;
  -- Case/decision/evidence/appeal/command rows and grant-change audit actions
  -- are deliberately not this read-access subtype.
 ELSIF p_relation IN('public.notification_push_attempts','public.notification_deliveries') THEN
  dataset:='NOTIFICATION_TECHNICAL_30D';kind:='PUSH';seconds:=2592000;
  subject:=CASE WHEN p_relation='public.notification_push_attempts' THEN (p_row->>'delivery_id')::uuid ELSE (p_row->>'id')::uuid END;
  SELECT * INTO d FROM public.notification_deliveries WHERE id=subject;
  IF NOT FOUND OR d.channel<>'PUSH' THEN RETURN NULL;END IF;
  SELECT * INTO e FROM public.user_activity_events WHERE id=d.event_id;
  IF NOT FOUND OR e.recipient_user_id<>d.recipient_user_id OR e.recipient_role<>d.recipient_role THEN RETURN NULL;END IF;
  owners:=ARRAY[d.recipient_user_id];actor:=d.recipient_user_id;
  IF EXISTS(SELECT 1 FROM private.support_evidence_v5 z
   WHERE z.source_id=e.entity_id AND z.source_kind IN('NEED','AGREEMENT','MESSAGE','GROUP_MESSAGE'))
   OR EXISTS(SELECT 1 FROM private.safety_reports sr
    WHERE(sr.need_id=e.entity_id OR sr.agreement_id=e.entity_id) AND(sr.status<>'RESOLVED'
     OR EXISTS(SELECT 1 FROM private.support_cases_v5 sc WHERE sc.safety_report_id=sr.id AND sc.status<>'CLOSED')))
  THEN RETURN NULL;END IF;
  IF p_relation='public.notification_push_attempts' THEN
   IF p_row->>'transport_state' NOT IN('PROVIDER_ACCEPTED','FINAL','UNKNOWN','SUPPRESSED')
    OR p_row->>'lease_id' IS NOT NULL
    OR coalesce((p_row->>'lease_until')::timestamptz>clock_timestamp(),false)
    OR coalesce((p_row->>'next_attempt_at')::timestamptz>clock_timestamp(),false) THEN RETURN NULL;END IF;
   admission:=p_row->'single_target_admission';
   IF admission='null'::jsonb THEN admission:=NULL;END IF;
   IF admission IS NOT NULL AND admission->>'schema'='PUSH_SINGLE_TARGET_V1' THEN
    IF (admission->>'receiptDeadline')::timestamptz>clock_timestamp() THEN RETURN NULL;END IF;
    admission:=jsonb_build_object('schema','PUSH_SINGLE_TARGET_RETIRED_V1',
     'authorizationId',p_row->>'single_target_authorization_id',
     'inputSha256',encode(extensions.digest(admission::text,'sha256'),'hex'));
   ELSIF admission IS NOT NULL AND admission->>'schema'<>'PUSH_SINGLE_TARGET_RETIRED_V1' THEN RETURN NULL;END IF;
   IF admission IS NULL AND d.push_started_at IS NOT NULL THEN
    -- The preserved parent push_started_at and dedupe identity fence every
    -- normal re-send path. No device-level receipt is still needed here.
    op:='DELETE';
   ELSE
    op:='UPDATE';patch:=jsonb_build_object('device_id',NULL,'device_revision',NULL,'provider_ticket_id',NULL,
     'error_code',NULL,'lease_id',NULL,'lease_until',NULL,'next_attempt_at',NULL,
     'ticket_received_at',NULL,'receipt_checked_at',NULL,'last_claimed_at',NULL,'rejected_ticket_ids','[]'::jsonb,
     'single_target_admission',admission,
     'single_target_claimed_at',CASE WHEN admission IS NOT NULL THEN coalesce(p_row->'single_target_claimed_at',p_row->'created_at') ELSE 'null'::jsonb END);
    -- A JSON null is not SQL NULL when coalescing an original row document.
    IF admission IS NOT NULL AND patch->'single_target_claimed_at'='null'::jsonb
    THEN patch:=patch||jsonb_build_object('single_target_claimed_at',p_row->'created_at');END IF;
   END IF;
  ELSE
   IF (d.push_started_at IS NULL AND d.state NOT IN('FAILED_FINAL','EXPIRED','SUPPRESSED'))
    OR EXISTS(SELECT 1 FROM public.notification_push_attempts a WHERE a.delivery_id=d.id
      AND(a.transport_state IS NULL OR a.transport_state NOT IN('PROVIDER_ACCEPTED','FINAL','UNKNOWN','SUPPRESSED')
       OR a.lease_id IS NOT NULL OR a.lease_until>clock_timestamp() OR a.next_attempt_at>clock_timestamp()))
   THEN RETURN NULL;END IF;
   op:='UPDATE';patch:=jsonb_build_object('title','','body','');
  END IF;
 ELSE RETURN NULL;END IF;
 due:=created+make_interval(secs=>seconds);
 IF due>clock_timestamp() OR (op='UPDATE' AND (p_row||patch)=p_row) THEN RETURN NULL;END IF;
 SELECT coalesce(array_agg(DISTINCT x ORDER BY x),ARRAY[]::uuid[]) INTO owners FROM unnest(owners) q(x) WHERE x IS NOT NULL;
 IF EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.active AND h.conversation_id IS NULL AND h.account_id=ANY(owners))
  OR EXISTS(SELECT 1 FROM private.account_closure_requests z WHERE z.account_id=ANY(owners) AND z.state IN('READY','EXECUTING','FAILED'))
  OR EXISTS(SELECT 1 FROM private.closure_executions_v5 z WHERE z.account_id=ANY(owners) AND z.state='EXECUTING')
 THEN RETURN NULL;END IF;
 v:=jsonb_build_object('relation',p_relation,'rowId',p_row->>'id','dataset',dataset,'kind',kind,'operation',op,
  'createdAt',created,'dueAt',due,'retentionSeconds',seconds,'owners',to_jsonb(owners),'actor',actor,'subject',subject,
  'patch',patch,'beforeSha256',encode(extensions.digest(p_row::text,'sha256'),'hex'));
 RETURN v;
END $function$;


CREATE OR REPLACE FUNCTION private.retention_operational_lock(v jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid;subject uuid:=(v->>'subject')::uuid;kind text:=v->>'kind';
BEGIN
 IF v IS NULL OR kind NOT IN('EXPORT','RETENTION','BLOCK','SUPPORT_ACCESS','PUSH') THEN RETURN false;END IF;
 -- These are the existing producer serializers. NOWAIT/SKIP LOCKED keeps a
 -- busy or protected old row from hiding a later independent due row.
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 IF kind='PUSH' AND NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) THEN RETURN false;END IF;
 IF kind IN('BLOCK','SUPPORT_ACCESS','PUSH') THEN
  IF NOT pg_try_advisory_xact_lock_shared(private.support_operator_key_v5()) THEN RETURN false;END IF;
  BEGIN
   -- Safety-report admission has no common per-pair writer lock. This short
   -- nonwaiting fence is required to recheck actual evidence without a race.
   LOCK TABLE private.safety_reports,private.support_evidence_v5 IN SHARE MODE NOWAIT;
  EXCEPTION WHEN lock_not_available THEN RETURN false;END;
 END IF;
 FOR u IN SELECT value::uuid FROM jsonb_array_elements_text(v->'owners') ORDER BY value LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(u))
   OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||u::text,0))
  THEN RETURN false;END IF;
  IF kind='EXPORT' AND NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:data-export:'||u::text,0)) THEN RETURN false;END IF;
 END LOOP;
 IF kind='PUSH' THEN
  PERFORM 1 FROM public.notification_deliveries WHERE id=subject FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
 ELSIF kind='EXPORT' THEN
  IF EXISTS(SELECT 1 FROM public.data_export_requests WHERE id=subject) THEN
   PERFORM 1 FROM public.data_export_requests WHERE id=subject FOR UPDATE SKIP LOCKED;
   IF NOT FOUND THEN RETURN false;END IF;
  END IF;
 ELSIF kind='RETENTION' AND subject IS NOT NULL THEN
  IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=subject) THEN
   PERFORM 1 FROM private.retention_jobs WHERE id=subject FOR UPDATE SKIP LOCKED;
   IF NOT FOUND THEN RETURN false;END IF;
  END IF;
 ELSIF kind='BLOCK' THEN
  IF NOT pg_try_advisory_xact_lock(private.safety_pair_key((v->>'actor')::uuid,subject)) THEN RETURN false;END IF;
  PERFORM 1 FROM private.account_blocks WHERE blocker_account_id=(v->>'actor')::uuid AND blocked_account_id=subject FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
 ELSIF kind='SUPPORT_ACCESS' AND subject IS NOT NULL THEN
  PERFORM 1 FROM private.support_cases_v5 WHERE id=subject FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
 END IF;
 RETURN true;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_operational_delete_allowed(rel oid,before_row jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE v jsonb;b jsonb;locked jsonb;
BEGIN
 -- The immutable trigger supplies OLD itself. There is no writable GUC,
 -- operator flag, payload-wide exception or fabricated retention job.
 IF rel<>'private.support_operator_audit_v5'::regclass OR pg_trigger_depth()<1
  OR(auth.role() IS DISTINCT FROM 'service_role' AND session_user<>'postgres') THEN RETURN false;END IF;
 v:=private.retention_operational_candidate('private.support_operator_audit_v5',before_row);
 IF v IS NULL OR v->>'dataset'<>'SECURITY_LOGS_90D' OR v->>'operation'<>'DELETE'
  OR NOT private.retention_operational_lock(v) THEN RETURN false;END IF;
 b:=private.retention_operational_binding('SECURITY_LOGS_90D');
 locked:=private.retention_operational_candidate('private.support_operator_audit_v5',before_row);
 RETURN b IS NOT NULL AND coalesce(private.retention_ai_source_ready(),false) AND locked=v;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_operational_apply_row(p_relation text,p_row_id text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE rel regclass;id_type text;before_row jsonb;locked_row jsonb;v jsonb;fresh jsonb;b jsonb;binding_after jsonb;
 after_row jsonb;assignment text;changed integer;
BEGIN
 IF(auth.role() IS DISTINCT FROM 'service_role' AND session_user<>'postgres') THEN RETURN false;END IF;
 IF p_relation NOT IN('private.marketplace_audit_log','private.support_operator_audit_v5',
  'public.notification_push_attempts','public.notification_deliveries') THEN RETURN false;END IF;
 rel:=p_relation::regclass;id_type:=CASE WHEN p_relation='private.marketplace_audit_log' THEN 'bigint' ELSE 'uuid' END;
 -- Only these four exact relations are executable. Text IDs preserve the
 -- existing bigint audit identity; no float or new surrogate identity is used.
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1::%s',rel,id_type) INTO before_row USING p_row_id;
 IF before_row IS NULL THEN RETURN false;END IF;
 v:=private.retention_operational_candidate(p_relation,before_row);
 IF v IS NULL OR NOT private.retention_operational_lock(v) THEN RETURN false;END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1::%s FOR UPDATE SKIP LOCKED',rel,id_type)
  INTO locked_row USING p_row_id;
 IF locked_row IS NULL OR locked_row IS DISTINCT FROM before_row THEN RETURN false;END IF;
 fresh:=private.retention_operational_candidate(p_relation,locked_row);
 b:=private.retention_operational_binding(v->>'dataset');
 IF fresh IS DISTINCT FROM v OR b IS NULL OR NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN false;END IF;
 -- Pure database work commits with this transaction. A crash rolls it all
 -- back; a retry sees the same row or its canonical minimal receipt.
 IF v->>'operation'='DELETE' THEN
  EXECUTE format('DELETE FROM %s t WHERE id=$1::%s AND to_jsonb(t)=$2',rel,id_type) USING p_row_id,locked_row;
 ELSE
  after_row:=locked_row||(v->'patch');
  SELECT string_agg(format('%1$I=x.%1$I',key),',' ORDER BY key) INTO assignment FROM jsonb_object_keys(v->'patch') k(key);
  EXECUTE format('UPDATE %s t SET %s FROM jsonb_populate_record(NULL::%s,$3) x WHERE t.id=$1::%s AND to_jsonb(t)=$2',rel,assignment,rel,id_type)
   USING p_row_id,locked_row,after_row;
 END IF;
 GET DIAGNOSTICS changed=ROW_COUNT;
 binding_after:=private.retention_operational_binding(v->>'dataset');
 IF binding_after IS NULL OR binding_after->>'sha256' IS DISTINCT FROM b->>'sha256'
  OR NOT coalesce(private.retention_ai_source_ready(),false) THEN
  RAISE EXCEPTION 'RETENTION_OPERATIONAL_AUTHORIZATION_CHANGED' USING ERRCODE='55000';
 END IF;
 RETURN changed=1;
END $function$;


CREATE OR REPLACE FUNCTION private.retention_operational_maintenance(p_batch integer DEFAULT 25)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE target record;candidate record;changed integer;deferred integer;outcomes jsonb:='{}'::jsonb;
 budget integer:=greatest(1,least(coalesce(p_batch,25),25));
BEGIN
 IF(auth.role() IS DISTINCT FROM 'service_role' AND session_user<>'postgres') THEN
  RETURN jsonb_build_object('state','NOT_ADMITTED','mutatedRows',0);
 END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN
  RETURN jsonb_build_object('state','NOT_READY','code','SOURCE_NOT_READY','mutatedRows',0);
 END IF;
 IF private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NULL
  AND private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NULL
  AND private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL THEN
  RETURN jsonb_build_object('state','NOT_READY','code','POLICY_NOT_READY','mutatedRows',0);
 END IF;
 FOR target IN SELECT * FROM(VALUES
  ('private.marketplace_audit_log','(event_type IN(''DATA_EXPORT_REQUESTED'',''DATA_EXPORT_PROCESSING'',''DATA_EXPORT_READY'',''DATA_EXPORT_ATTEMPT_FAILED'',''DATA_EXPORT_ARTIFACT_DELETED'',''DATA_EXPORT_CLEANUP_RETRY'',''DATA_EXPORT_EXPIRED'',''DATA_EXPORT_CANCELLED'',''DATA_EXPORT_REVOKED'',''DATA_EXPORT_DOWNLOAD_AUTHORIZED'',''RETENTION_JOB_CLAIMED'',''RETENTION_DELETE_COMPLETED'',''RETENTION_DELETE_DEFERRED'',''RETENTION_LEGAL_CONSENT_DELETED'') AND created_at<=clock_timestamp()-interval ''2592000 seconds'') OR(event_type IN(''ACCOUNT_BLOCKED'',''ACCOUNT_UNBLOCKED'') AND created_at<=clock_timestamp()-interval ''7776000 seconds'')'),
  ('public.notification_push_attempts','transport_state IN(''PROVIDER_ACCEPTED'',''FINAL'',''UNKNOWN'',''SUPPRESSED'') AND(single_target_admission->>''schema'') IS DISTINCT FROM ''PUSH_SINGLE_TARGET_RETIRED_V1'' AND created_at<=clock_timestamp()-interval ''2592000 seconds'''),
  ('public.notification_deliveries','channel=''PUSH'' AND(title<>'''' OR body<>'''') AND created_at<=clock_timestamp()-interval ''2592000 seconds'''),
  ('private.support_operator_audit_v5','action IN(''DETAIL_READ'',''MEDIA_READ'',''MARK_READ'',''INBOX_OPERATOR'',''INBOX_SAFETY'') AND created_at<=clock_timestamp()-interval ''7776000 seconds''')
 )q(relation_name,predicate) LOOP
  changed:=0;deferred:=0;
  FOR candidate IN EXECUTE format('SELECT id::text AS row_id FROM %s WHERE %s ORDER BY created_at,id',target.relation_name::regclass,target.predicate) LOOP
   IF private.retention_operational_apply_row(target.relation_name,candidate.row_id)
    THEN changed:=changed+1;ELSE deferred:=deferred+1;END IF;
   -- Bound real mutations per existing subtype, not the first inspected rows.
   -- Protected or busy rows cannot starve a later unrelated due record.
   EXIT WHEN changed>=budget;
  END LOOP;
  outcomes:=outcomes||jsonb_build_object(target.relation_name,jsonb_build_object('mutatedRows',changed,'deferred',deferred));
 END LOOP;
 RETURN jsonb_build_object('state','COMPLETED_SCAN','relations',outcomes,'databaseTransactionOnly',true,
  'supportCaseOrEvidenceDeleted',false,'businessRecoveryReceiptsDeleted',false,'newExternalAction',false);
END $function$;

CREATE OR REPLACE FUNCTION private.support_immutable_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 -- Only the expired read-access subtype can leave this immutable relation.
 if TG_OP='DELETE' and private.retention_operational_delete_allowed(TG_RELID,to_jsonb(OLD)) then return OLD;end if;
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;
 raise exception 'SUPPORT_HISTORY_IMMUTABLE' using errcode='55000';end $function$;

CREATE OR REPLACE FUNCTION private.admit_push_single_target_v1(p_admission_id uuid, p_authorization_id uuid, p_recipient_user_id uuid, p_recipient_role text, p_event_id uuid, p_delivery_id uuid, p_device_id uuid, p_device_revision bigint, p_bound_session_id uuid, p_expires_at timestamp with time zone, p_receipt_deadline timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare d public.notification_deliveries%rowtype; dev public.notification_push_devices%rowtype;
 a public.notification_push_attempts%rowtype; meta jsonb; why text; v_now timestamptz:=clock_timestamp();
begin
 if current_user<>'postgres' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_admission_id is null or p_authorization_id is null or p_recipient_user_id is null
  or p_recipient_role is null or p_recipient_role not in ('REQUESTER','WORKER')
  or p_event_id is null or p_delivery_id is null or p_device_id is null or p_device_revision is null or p_device_revision<0
  or p_bound_session_id is null or p_expires_at is null or p_receipt_deadline is null
  or not isfinite(p_expires_at) or not isfinite(p_receipt_deadline)
  or p_receipt_deadline<=p_expires_at or p_receipt_deadline>p_expires_at+interval '24 hours'
 then raise exception 'INVALID_PUSH_ADMISSION' using errcode='22023'; end if;
 meta:=jsonb_build_object('schema','PUSH_SINGLE_TARGET_V1','authorizationId',p_authorization_id,
  'recipientAccountId',p_recipient_user_id,'recipientRole',p_recipient_role,'eventId',p_event_id,
  'eventType','MESSAGE_RECEIVED','deviceId',p_device_id,'deviceRevision',p_device_revision,
  'boundSessionId',p_bound_session_id,'expiresAt',p_expires_at,'receiptDeadline',p_receipt_deadline);
 -- Admission and claim share the existing cross-isolate serializer; no provider/token lock is held here.
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) then return jsonb_build_object('kind','BUSY'); end if;
 select * into d from public.notification_deliveries where id=p_delivery_id for update;
 if not found then raise exception 'PUSH_TARGET_UNAVAILABLE' using errcode='PT409'; end if;
 select * into a from public.notification_push_attempts where id=p_admission_id for update;
 if found then
  -- This authorization remains spent after its technical device/session
  -- payload is removed. Exact original input can recover its terminal result;
  -- any changed target/input still conflicts and can never regain a send.
  if a.single_target_admission->>'schema'='PUSH_SINGLE_TARGET_RETIRED_V1' then
   if a.delivery_id<>p_delivery_id or a.single_target_authorization_id IS DISTINCT FROM p_authorization_id
    or a.single_target_admission->>'inputSha256' IS DISTINCT FROM encode(extensions.digest(meta::text,'sha256'),'hex')
   then raise exception 'PUSH_ADMISSION_CONFLICT' using errcode='PT409';end if;
   return jsonb_build_object('kind','EXISTING','admissionId',a.id,'state',a.transport_state);
  end if;
  if a.delivery_id<>p_delivery_id or a.device_id is distinct from p_device_id or a.single_target_admission is distinct from meta
  then raise exception 'PUSH_ADMISSION_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('kind','EXISTING','admissionId',a.id,'state',a.transport_state);
 end if;
 if p_expires_at<=clock_timestamp() or d.channel<>'PUSH' or d.push_started_at is not null
  or d.state not in ('CREATED','QUEUED','FAILED_RETRYABLE')
  or d.event_id<>p_event_id or d.recipient_user_id<>p_recipient_user_id or d.recipient_role<>p_recipient_role
  or exists(select 1 from public.notification_push_attempts where delivery_id=d.id)
  or not exists(select 1 from public.user_activity_events e where e.id=p_event_id
   and e.recipient_user_id=p_recipient_user_id and e.recipient_role=p_recipient_role and e.event_type='MESSAGE_RECEIVED')
 then raise exception 'PUSH_TARGET_UNAVAILABLE' using errcode='PT409'; end if;
 why:=private.push_suppression(d);
 if why is not null then raise exception 'PUSH_TARGET_SUPPRESSED' using errcode='PT409'; end if;
 select * into dev from public.notification_push_devices where id=p_device_id;
 if not found or dev.user_id<>p_recipient_user_id or not dev.active or dev.platform not in ('ANDROID','IOS')
  or dev.revision<>p_device_revision or dev.bound_revision is distinct from dev.revision
  or dev.bound_session_id is distinct from p_bound_session_id or not private.push_session_valid(dev.user_id,dev.bound_session_id)
 then raise exception 'PUSH_DEVICE_CHANGED' using errcode='PT409'; end if;
 insert into public.notification_push_attempts(id,delivery_id,device_id,attempt_no,outcome,transport_state,device_revision,next_attempt_at,single_target_admission,single_target_authorization_id)
 values(p_admission_id,d.id,dev.id,1,'QUEUED','PENDING',dev.revision,v_now,meta,p_authorization_id);
 return jsonb_build_object('kind','ADMITTED','admissionId',p_admission_id);
end $function$;

CREATE OR REPLACE FUNCTION private.admit_push_opportunity_single_target_v1(p_admission_id uuid, p_authorization_id uuid, p_recipient_user_id uuid, p_event_id uuid, p_delivery_id uuid, p_device_id uuid, p_device_revision bigint, p_bound_session_id uuid, p_expires_at timestamp with time zone, p_receipt_deadline timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare
 d public.notification_deliveries%rowtype;
 dev public.notification_push_devices%rowtype;
 a public.notification_push_attempts%rowtype;
 meta jsonb;
 v_now timestamptz:=clock_timestamp();
begin
 if current_user<>'postgres' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_admission_id is null or p_authorization_id is null or p_recipient_user_id is null or p_event_id is null
  or p_delivery_id is null or p_device_id is null or p_device_revision is null or p_device_revision<0
  or p_bound_session_id is null or p_expires_at is null or p_receipt_deadline is null
  or not isfinite(p_expires_at) or not isfinite(p_receipt_deadline)
  or p_receipt_deadline<=p_expires_at or p_receipt_deadline>p_expires_at+interval '24 hours'
 then raise exception 'INVALID_PUSH_ADMISSION' using errcode='22023'; end if;
 meta:=jsonb_build_object(
  'schema','PUSH_SINGLE_TARGET_V1','authorizationId',p_authorization_id,
  'recipientAccountId',p_recipient_user_id,'recipientRole','WORKER',
  'eventId',p_event_id,'eventType','OPPORTUNITY_AVAILABLE',
  'deviceId',p_device_id,'deviceRevision',p_device_revision,'boundSessionId',p_bound_session_id,
  'expiresAt',p_expires_at,'receiptDeadline',p_receipt_deadline);
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0))
 then return jsonb_build_object('kind','BUSY'); end if;
 select * into d from public.notification_deliveries where id=p_delivery_id for update;
 if not found then raise exception 'PUSH_TARGET_UNAVAILABLE' using errcode='PT409'; end if;
 select * into a from public.notification_push_attempts where id=p_admission_id for update;
 if found then
  -- This authorization remains spent after its technical device/session
  -- payload is removed. Exact original input can recover its terminal result;
  -- any changed target/input still conflicts and can never regain a send.
  if a.single_target_admission->>'schema'='PUSH_SINGLE_TARGET_RETIRED_V1' then
   if a.delivery_id<>p_delivery_id or a.single_target_authorization_id IS DISTINCT FROM p_authorization_id
    or a.single_target_admission->>'inputSha256' IS DISTINCT FROM encode(extensions.digest(meta::text,'sha256'),'hex')
   then raise exception 'PUSH_ADMISSION_CONFLICT' using errcode='PT409';end if;
   return jsonb_build_object('kind','EXISTING','admissionId',a.id,'state',a.transport_state);
  end if;
  if a.delivery_id<>p_delivery_id or a.device_id is distinct from p_device_id
   or a.single_target_admission is distinct from meta
  then raise exception 'PUSH_ADMISSION_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('kind','EXISTING','admissionId',a.id,'state',a.transport_state);
 end if;
 -- Replayed immutable input can recover only its existing terminal receipt.
 -- Freshness is mandatory only when authorizing a genuinely new admission.
 if p_expires_at<=v_now or p_expires_at>v_now+interval '24 hours'
 then raise exception 'INVALID_PUSH_ADMISSION' using errcode='22023'; end if;
 if d.channel<>'PUSH' or d.push_started_at is not null or d.state not in ('CREATED','QUEUED','FAILED_RETRYABLE')
  or d.event_id<>p_event_id or d.recipient_user_id<>p_recipient_user_id or d.recipient_role<>'WORKER'
  or exists(select 1 from public.notification_push_attempts where delivery_id=d.id)
  or not exists(
    select 1 from public.user_activity_events e
    join public.needs n on n.id=e.entity_id
    join public.app_profiles p on p.account_id=p_recipient_user_id and p.kind='WORKER' and p.profile_status='ACTIVE'
    join public.opportunity_deliveries od on od.worker_profile_id=p.id and od.worker_account_id=p_recipient_user_id
      and od.need_id=n.id and od.need_revision=n.revision
    where e.id=p_event_id and e.recipient_user_id=p_recipient_user_id and e.recipient_role='WORKER'
      and e.event_type='OPPORTUNITY_AVAILABLE' and e.entity_type='NEED' and e.entity_version=n.revision
      and e.dedupe_key='opp:'||n.id::text||':'||n.revision::text||':'||p_recipient_user_id::text
      and n.status in('PUBLISHED','SELECTION') and n.requester_account_id is not null
      and n.requester_account_id<>p_recipient_user_id
      and od.status in ('READY','SEEN','RESPONDED')
      and od.expires_at>=p_expires_at
      and private.accounts_same_world(n.requester_account_id,p_recipient_user_id)
      and not private.safety_event_blocked(e)
      and exists(select 1 from public.notification_deliveries inapp
        where inapp.event_id=e.id and inapp.recipient_user_id=p_recipient_user_id
          and inapp.recipient_role='WORKER' and inapp.channel='IN_APP'
          and inapp.dedupe_key=e.dedupe_key||':in_app'
          and inapp.state in ('CREATED','SENT','DELIVERED','READ') and inapp.suppression_reason is null)
   )
 then raise exception 'PUSH_TARGET_UNAVAILABLE' using errcode='PT409'; end if;
 if private.push_suppression(d) is not null
 then raise exception 'PUSH_TARGET_SUPPRESSED' using errcode='PT409'; end if;
 select * into dev from public.notification_push_devices where id=p_device_id;
 if not found or dev.user_id<>p_recipient_user_id or not dev.active or dev.platform not in('ANDROID','IOS')
  or dev.revision<>p_device_revision or dev.bound_revision is distinct from dev.revision
  or dev.bound_session_id is distinct from p_bound_session_id
  or not private.push_session_valid(dev.user_id,dev.bound_session_id)
 then raise exception 'PUSH_DEVICE_CHANGED' using errcode='PT409'; end if;
 insert into public.notification_push_attempts(
 id,delivery_id,device_id,attempt_no,outcome,transport_state,device_revision,next_attempt_at,
 single_target_admission,single_target_authorization_id)
 values(p_admission_id,d.id,dev.id,1,'QUEUED','PENDING',dev.revision,v_now,meta,p_authorization_id);
 return jsonb_build_object('kind','ADMITTED','admissionId',p_admission_id);
end;
$function$;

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
 if m-ARRAY['needTerminal','legalConsent','agreementMessages','unfinishedUpload','agreementCore','technicalLogs','notificationTechnical','securityLogs']-ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256']<>'{}'::jsonb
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


CREATE OR REPLACE FUNCTION private.retention_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE i integer;j jsonb;r jsonb;consent jsonb;agreements jsonb;uploads jsonb;core jsonb;operational jsonb;deleted integer:=0;needs integer:=0;deferred integer:=0;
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
 uploads:=private.retention_upload_maintenance(p_batch);
 core:=private.retention_core_maintenance(p_batch);
 operational:=private.retention_operational_maintenance(p_batch);
 RETURN jsonb_build_object('deletedConversations',deleted,'deletedNeeds',needs,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code','storageCleanup','TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA','legalConsent',consent,'agreementMessages',agreements,'unfinishedUploads',uploads,'agreementCore',core,'operational',operational);
END $function$;


CREATE OR REPLACE FUNCTION public.rpc_get_retention_execution_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;n jsonb;l jsonb;g jsonb;u jsonb;c jsonb;t jsonb;p jsonb;a jsonb;s boolean;unsupported jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000';END IF;
 b:=private.retention_execution_binding();n:=private.retention_need_binding();l:=private.retention_legal_consent_binding();g:=private.retention_agreement_binding();u:=private.retention_upload_binding();c:=private.retention_core_binding();t:=private.retention_operational_binding('TECHNICAL_LOGS_30D');p:=private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D');a:=private.retention_operational_binding('SECURITY_LOGS_90D');s:=coalesce(private.retention_ai_source_ready(),false);
 SELECT coalesce(jsonb_agg(code ORDER BY code),'[]'::jsonb) INTO unsupported FROM private.retention_data_classes
  WHERE active AND code NOT IN('AI_VOLATILE','NEED_PUBLIC','LEGAL_CONSENT','AGREEMENT_MESSAGES','MEDIA_OBJECTS','AGREEMENT_CORE','AUDIT_SECURITY_LOGS','NOTIFICATION_DELIVERY');
 RETURN jsonb_build_object('engineVersion','R10_RETENTION_V7','executionAdmitted',s AND (b IS NOT NULL OR n IS NOT NULL OR l IS NOT NULL OR g IS NOT NULL OR u IS NOT NULL OR c IS NOT NULL OR t IS NOT NULL OR p IS NOT NULL OR a IS NOT NULL),
  'policyVersion',b->>'policyVersion','datasets',jsonb_build_array(
   jsonb_build_object('dataset','AI_ABANDONED_UNBOUND','dataClass','AI_VOLATILE','action','DELETE','ready',s AND b IS NOT NULL,
    'reason',CASE WHEN b IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','NEED_TERMINAL_UNAGREED','dataClass','NEED_PUBLIC','action','DELETE','ready',s AND n IS NOT NULL,
    'reason',CASE WHEN n IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','LEGAL_CONSENT_CLOSED','dataClass','LEGAL_CONSENT','action','DELETE','ready',s AND l IS NOT NULL,
    'reason',CASE WHEN l IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','AGREEMENT_MESSAGES','dataClass','AGREEMENT_MESSAGES','action','REDACT_CONTENT_AND_DELETE_MEDIA',
    'scope','PROVEN_COMPLETED_ONLY','calendarYears',1,'calendarZone','UTC','ready',s AND g IS NOT NULL,
    'reason',CASE WHEN g IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','MEDIA_UPLOAD_UNFINISHED','dataClass','MEDIA_OBJECTS','action','DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT',
    'scope','PROCESSING_STAGED_ONLY','retentionSeconds',86400,'ready',s AND u IS NOT NULL,
    'reason',CASE WHEN u IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','AGREEMENT_CORE','dataClass','AGREEMENT_CORE','action','MINIMIZE_COMPLETED_PRESERVE_RECEIPTS',
    'scope','PROVEN_COMPLETED_ONLY','calendarYears',3,'calendarZone','UTC','ready',s AND c IS NOT NULL,
    'reason',CASE WHEN c IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','TECHNICAL_LOGS_30D','dataClass','AUDIT_SECURITY_LOGS','action','DELETE_SETTLED_OPERATIONS',
    'scope','SETTLED_EXPORT_RETENTION_EVENTS_ONLY','retentionSeconds',2592000,'ready',s AND t IS NOT NULL,
    'reason',CASE WHEN t IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','NOTIFICATION_TECHNICAL_30D','dataClass','NOTIFICATION_DELIVERY','action','MINIMIZE_TERMINAL_TRANSPORT_PRESERVE_REPLAY',
    'scope','PUSH_ONLY_TERMINAL_TRANSPORT','retentionSeconds',2592000,'ready',s AND p IS NOT NULL,
    'reason',CASE WHEN p IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','SECURITY_LOGS_90D','dataClass','AUDIT_SECURITY_LOGS','action','DELETE_ACCESS_LOGS_PRESERVE_CASES',
    'scope','OPERATOR_ACCESS_AND_BLOCK_EVENTS_ONLY','retentionSeconds',7776000,'ready',s AND a IS NOT NULL,
    'reason',CASE WHEN a IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END)),
  'unsupportedDataClasses',unsupported,'storageCleanup','TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA');
END $function$;


CREATE OR REPLACE FUNCTION private.closure_source_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(private.closure_schema_digest_v5_139()||':'||private.closure_erasure_program_digest_v5()||':'||private.agreement_invalidation_surface_v1()||':'||private.agreement_voice_surface_v1()||':'||string_agg(signature||':'||md5(p.prosrc),E'\n' order by signature),'UTF8'),'sha256'),'hex')
 from unnest(array['private.retention_operational_binding(text)','private.retention_operational_candidate(text,jsonb)','private.retention_operational_lock(jsonb)','private.retention_operational_delete_allowed(oid,jsonb)','private.retention_operational_apply_row(text,text)','private.retention_operational_maintenance(integer)','private.admit_push_opportunity_single_target_v1(uuid,uuid,uuid,uuid,uuid,uuid,bigint,uuid,timestamp with time zone,timestamp with time zone)','private.retention_core_binding()','private.retention_core_candidate(uuid)','private.retention_core_blocker(jsonb)','private.retention_core_lock(uuid)','private.retention_core_relations()','private.retention_core_scope(text)','private.retention_core_patch(text,jsonb)','private.retention_core_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_core_job_admitted(jsonb)','private.retention_core_apply_row(uuid,text,tid,jsonb)','private.claim_core_retention_job(uuid)','private.execute_core_retention_job(uuid,uuid)','private.retention_core_maintenance(integer)','private.retention_core_subject(text,jsonb)','private.retention_core_row_fence()','private.retention_core_document(uuid)','private.retention_core_read_projection(text,jsonb)','private.closure_guard_owned_write()','private.safety_guard_interaction_write()','private.media_evidence_immutable_v5()','public.rpc_propose_agreement_change_v2(uuid,integer,jsonb,text,text)','public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)','public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)','public.rpc_get_agreement_workspace(uuid)','public.rpc_list_my_agreements_page(text,integer,timestamp with time zone,uuid)','public.rpc_list_my_agreement_groups_page(jsonb,integer,jsonb)','public.rpc_list_my_applications_page(text,integer,timestamp with time zone,uuid,integer)','public.rpc_read_own_application_command_state_v1(uuid,uuid)','private.retention_upload_binding()','private.retention_upload_document(text,uuid)','private.retention_upload_candidate(text,uuid)','private.retention_upload_blocker(jsonb)','private.retention_upload_lock(text,uuid)','private.retention_upload_retired(text,uuid)','private.retention_upload_project(text,jsonb)','private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_upload_row_fence()','private.retention_upload_apply_row(uuid)','private.claim_upload_retention_job(uuid)','private.execute_upload_retention_job(uuid,uuid)','private.retention_upload_maintenance(integer)','private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_upload_storage_delete_allowed(text,text,uuid)','private.media_asset_document(private.owned_media_assets)','public.rpc_claim_media_upload_service(uuid,text,uuid,uuid,text,integer,text)','public.rpc_stage_media_upload_service(uuid,uuid,uuid,text,integer,integer,integer)','public.rpc_dispatch_media_upload_service(uuid,uuid,uuid)','public.rpc_settle_media_upload_service(uuid,uuid,text,text)','public.rpc_complete_media_upload_service(uuid,uuid,text)','public.rpc_fail_media_upload_service(uuid,uuid,uuid)','public.rpc_cancel_media_upload(uuid,uuid)','public.rpc_discard_profile_avatar(uuid)','private.agreement_execution_cancelled_clock_v1()','private.agreement_cancellation_facts_v1(uuid)','private.retention_agreement_binding()','private.retention_agreement_candidate(uuid,uuid,uuid)','private.retention_agreement_lock(uuid,uuid,uuid)','private.retention_agreement_held(jsonb)','private.retention_agreement_assets(private.retention_jobs)','private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean)','private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_agreement_apply_row(uuid,regclass,uuid)','private.claim_agreement_retention_job(uuid)','private.execute_agreement_retention_job(uuid,uuid)','private.retention_agreement_maintenance(integer)','private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_delete_allowed(text,text,uuid)','private.ai_task_review_immutable()','private.claim_need_retention_job(uuid)','private.claim_retention_job(uuid)','private.dispatch_match_fact_capture_v1()','private.edge_worker_tick_v5(timestamp with time zone)','private.execute_need_retention_job(uuid,uuid)','private.execute_retention_job(uuid,uuid)','private.guard_ai_fact_schema()','private.guard_ai_fact_write()','private.guard_media_evidence_asset_v5()','private.guard_need_edit_base_marker()','private.guard_need_write()','private.guard_profile_write()','private.guard_remaining_search_close_fields()','private.guard_retention_ai_origin()','private.reject_need_publication_decision_mutation()','private.retention_assert_media_path_available(text)','private.retention_execution_binding()','private.retention_legal_consent_binding()','private.retention_legal_consent_maintenance(integer)','public.rpc_accept_legal_bundle(text)','public.rpc_accept_reviewed_legal_bundle(text,text,text)','private.closure_assert_open(uuid,uuid)','private.closure_account_key(uuid)','private.closure_account_restricted(uuid)','private.retention_maintenance(integer)','private.retention_need_account_held(uuid)','private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)','private.retention_need_binding()','private.retention_need_candidate(uuid,timestamp with time zone)','private.retention_need_conversation_held(uuid,uuid)','private.retention_need_conversations(uuid)','private.retention_need_ids(jsonb,text)','private.retention_need_media_exclusive(uuid,uuid)','private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_need_patch(text,jsonb,text)','private.retention_need_relations()','private.retention_need_row_blocker(private.retention_jobs,text,jsonb)','private.retention_need_scope(text)','private.retention_need_scope_snapshot(uuid,jsonb)','private.retention_need_terminal_clock()','private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)','private.retention_storage_path_retired(text)','private.retention_storage_write_fence()','private.set_updated_at()','public.rpc_ai_need_review_v2(uuid)','public.rpc_claim_retention_storage_action_service()','public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)','public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)','public.rpc_get_ai_confirmed_pin_state(uuid)','public.rpc_get_need_location_review(uuid)','public.rpc_get_retention_execution_status()','public.rpc_read_task(uuid)','public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)','rls_private.retention_need_source_visible(uuid)','private.data_export_descriptor(uuid,uuid)','private.data_export_lock(uuid,uuid,boolean)','private.data_export_maintenance(integer)','private.data_export_part_document(private.data_export_artifacts)','private.revoke_data_export_receipt(uuid,uuid)','public.rpc_authorize_data_export_download(uuid,uuid)','public.rpc_claim_data_export(uuid,uuid)','public.rpc_claim_data_export_cleanup(uuid,uuid)','public.rpc_complete_data_export(uuid,uuid,bigint,text)','public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)','public.rpc_confirm_data_export_download(uuid,uuid)','public.rpc_fail_data_export(uuid,uuid,text,boolean)','public.rpc_get_data_export_status()','public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)','public.rpc_renew_data_export_lease(uuid,uuid)','public.rpc_request_data_export(text)','public.rpc_resolve_data_export_download(uuid,uuid,uuid)','private.capture_agreement_media_v5(uuid,integer,boolean)','private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)',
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
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=312
$function$;



CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array['private.retention_operational_binding(text)','private.retention_operational_candidate(text,jsonb)','private.retention_operational_lock(jsonb)','private.retention_operational_delete_allowed(oid,jsonb)','private.retention_operational_apply_row(text,text)','private.retention_operational_maintenance(integer)','private.admit_push_opportunity_single_target_v1(uuid,uuid,uuid,uuid,uuid,uuid,bigint,uuid,timestamp with time zone,timestamp with time zone)','private.retention_core_binding()','private.retention_core_candidate(uuid)','private.retention_core_blocker(jsonb)','private.retention_core_lock(uuid)','private.retention_core_relations()','private.retention_core_scope(text)','private.retention_core_patch(text,jsonb)','private.retention_core_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_core_job_admitted(jsonb)','private.retention_core_apply_row(uuid,text,tid,jsonb)','private.claim_core_retention_job(uuid)','private.execute_core_retention_job(uuid,uuid)','private.retention_core_maintenance(integer)','private.retention_core_subject(text,jsonb)','private.retention_core_row_fence()','private.retention_core_document(uuid)','private.retention_core_read_projection(text,jsonb)','private.closure_guard_owned_write()','private.safety_guard_interaction_write()','private.media_evidence_immutable_v5()','public.rpc_propose_agreement_change_v2(uuid,integer,jsonb,text,text)','public.rpc_get_agreement_workspace(uuid)','public.rpc_list_my_agreements_page(text,integer,timestamp with time zone,uuid)','public.rpc_list_my_agreement_groups_page(jsonb,integer,jsonb)','public.rpc_list_my_applications_page(text,integer,timestamp with time zone,uuid,integer)','public.rpc_read_own_application_command_state_v1(uuid,uuid)','private.execute_retention_job(uuid,uuid)','private.retention_upload_binding()','private.retention_upload_document(text,uuid)','private.retention_upload_candidate(text,uuid)','private.retention_upload_blocker(jsonb)','private.retention_upload_lock(text,uuid)','private.retention_upload_retired(text,uuid)','private.retention_upload_project(text,jsonb)','private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_upload_row_fence()','private.retention_upload_apply_row(uuid)','private.claim_upload_retention_job(uuid)','private.execute_upload_retention_job(uuid,uuid)','private.retention_upload_maintenance(integer)','private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_upload_storage_delete_allowed(text,text,uuid)','private.agreement_photo_asset_guard_v5()','private.agreement_voice_asset_guard_v1()','private.agreement_photo_storage_guard_v5()','private.media_asset_document(private.owned_media_assets)','private.agreement_photo_document_v5(private.agreement_photo_uploads_v5)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','public.rpc_claim_media_upload_service(uuid,text,uuid,uuid,text,integer,text)','public.rpc_stage_media_upload_service(uuid,uuid,uuid,text,integer,integer,integer)','public.rpc_dispatch_media_upload_service(uuid,uuid,uuid)','public.rpc_settle_media_upload_service(uuid,uuid,text,text)','public.rpc_complete_media_upload_service(uuid,uuid,text)','public.rpc_fail_media_upload_service(uuid,uuid,uuid)','public.rpc_cancel_media_upload(uuid,uuid)','public.rpc_discard_profile_avatar(uuid)','public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','private.agreement_execution_cancelled_clock_v1()','private.agreement_cancellation_facts_v1(uuid)','private.retention_agreement_binding()','private.retention_agreement_candidate(uuid,uuid,uuid)','private.retention_agreement_lock(uuid,uuid,uuid)','private.retention_agreement_held(jsonb)','private.retention_agreement_assets(private.retention_jobs)','private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean)','private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_agreement_apply_row(uuid,regclass,uuid)','private.claim_agreement_retention_job(uuid)','private.execute_agreement_retention_job(uuid,uuid)','private.retention_agreement_maintenance(integer)','private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_delete_allowed(text,text,uuid)',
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


-- New helpers are callable only by the existing trusted database executor.
ALTER FUNCTION private.retention_operational_binding(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_binding(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_binding(text) TO postgres;
ALTER FUNCTION private.retention_operational_candidate(text,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_candidate(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_candidate(text,jsonb) TO postgres;
ALTER FUNCTION private.retention_operational_lock(jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_lock(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_lock(jsonb) TO postgres;
ALTER FUNCTION private.retention_operational_delete_allowed(oid,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_delete_allowed(oid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_delete_allowed(oid,jsonb) TO postgres;
ALTER FUNCTION private.retention_operational_apply_row(text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_apply_row(text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_apply_row(text,text) TO postgres;
ALTER FUNCTION private.retention_operational_maintenance(integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_operational_maintenance(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_operational_maintenance(integer) TO postgres;

DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
 WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_WRONG_TARGET';END IF;
 IF current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_BODY_CHECKS_REQUIRED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR NOT (private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL AND private.retention_need_binding() IS NULL AND private.retention_legal_consent_binding() IS NULL AND private.retention_agreement_binding() IS NULL AND private.retention_upload_binding() IS NULL AND private.retention_core_binding() IS NULL AND private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NULL AND private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NULL AND private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL)
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_REQUIRES_UNBOUND_UNATTESTED_SOURCE';END IF;
 IF EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state<>'CLOSED')
 OR EXISTS(SELECT 1 FROM private.account_closure_requests WHERE state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.retention_jobs WHERE status='CLAIMED' AND lease_until>clock_timestamp())
 OR EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE state='DISPATCHED')
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_ACTIVE_PRIVACY_WORK';END IF;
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
expected:='{"application_relations":{"row_count":170,"sha256":"9f859438ed32b7d80d5bbf9bb443d4a522d7d2424642739a5b59307cd9727ba0"},"constraints":{"row_count":1188,"sha256":"f2b906cc870d825b3a052c5833ebf180d02a7392cf9f5a5c35b9429e577939fb"},"default_acl":{"row_count":27,"sha256":"99d917a1a8dbc30f8ec80abd241d1ae069528e6fd1a018c40648e45c38762ac2"},"function_inventory":{"row_count":854,"sha256":"44586a85cb9fe1f660de435f55d1d0a2556b16a6712b34ceb051f5a490bdd002"},"indexes":{"row_count":437,"sha256":"b0ee6cff819e5d61fe4cc0ceb772944c508b4987d724a7df6a2b86b742f06577"},"managed_relation_contract":{"row_count":6,"sha256":"0db79d616bfcaeea256d0f21db75e102c6a8341082feab0a2256dadad38634a1"},"memberships":{"row_count":24,"sha256":"402cb405ac97706ddf9990f5589b0f9b7c664e093b05032a45462f519a7c9321"},"policies":{"row_count":88,"sha256":"37acd7699ea3ab74a68b05e258a9cd69ab42d55f5a3d016bc3cfc37d1a6459f5"},"safe_role_settings":{"row_count":13,"sha256":"4392b0f53c75e6ee94fff2fa225ad1a2efb40b002d54f71cc76ca1632a77674e"},"schemas":{"row_count":8,"sha256":"2a58e6949effb453673c59514e121987bc67d66101dab47876c7bc672f178ce9"},"triggers":{"row_count":196,"sha256":"6805aded0d638945b9bef59fc6145858b72a3933f527f029495f4f7fab23773e"}}'::jsonb;
IF observed IS DISTINCT FROM expected THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_FULL_CATALOG_DRIFT' USING DETAIL='OPERATIONAL850';END IF;
FOR entry IN SELECT * FROM jsonb_each_text('{"event_triggers":"ed22376d551ccd4a1c76740b83d57b476dfca81643f95dfdace6044cd7530c74","function_definitions":"690a244d6b932cfb085b3a49b8d94b5411c42d76f862c578316c6cbe1707cbea","sequences":"06f86dc6d418a8471afa428b772b61fc49e04a22df20454a608b6a053e66fe70","view_definitions":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"}'::jsonb) LOOP
 IF encode(sha256(convert_to((actual->entry.key)::text,'UTF8')),'hex') IS DISTINCT FROM entry.value THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXTRA_METADATA_DRIFT' USING DETAIL=entry.key;END IF;
END LOOP;END $catalog$;
DO $new_attributes$ DECLARE a record;seen integer:=0;BEGIN
 FOR a IN SELECT att.*,wanted.type_oid,wanted.position FROM pg_attribute att
 JOIN (VALUES ('media_relation','25',24),('media_asset_id','2950',25))
 wanted(name,type_oid,position) ON wanted.name=att.attname
 WHERE att.attrelid='private.retention_jobs'::regclass LOOP
  seen:=seen+1;
  IF a.attisdropped OR a.attnum<>a.position OR a.atttypid::text<>a.type_oid
   OR a.attnotnull OR a.atthasdef OR a.atthasmissing OR a.attidentity<>'' OR a.attgenerated<>''
  THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_NEW_ATTRIBUTE_INVALID';END IF;
IF a.attoptions IS NOT NULL
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_UNEXPECTED_NEW_ATTRIBUTE_OPTIONS';END IF;
 END LOOP;
 IF seen<>2 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_NEW_ATTRIBUTE_COUNT';END IF;
END $new_attributes$;
DO $physical$ DECLARE actual jsonb;previous jsonb;relation text;old_price jsonb;
 current_price boolean;previous_seals jsonb;current_seals jsonb;k text;BEGIN
 SELECT physical,seals INTO STRICT previous,previous_seals FROM pg_temp.operational_hosted_before;
 FOREACH relation IN ARRAY ARRAY['public.marketplace_responses','public.marketplace_response_versions'] LOOP
  SELECT a INTO STRICT old_price FROM jsonb_array_elements(previous) r,
   LATERAL jsonb_array_elements(r->'attributes') a WHERE r->>'relation'=relation AND a->>'attname'='price_rsd';
  SELECT attnotnull INTO STRICT current_price FROM pg_attribute
   WHERE attrelid=relation::regclass AND attname='price_rsd' AND NOT attisdropped;
  IF old_price->'attnotnull' IS DISTINCT FROM 'true'::jsonb OR current_price IS DISTINCT FROM false
  THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_EXACT_PRICE_NULLABILITY_REQUIRED';END IF;
 END LOOP;
SELECT coalesce(jsonb_agg(jsonb_build_object('relation',c.oid::regclass::text,'relnatts',c.relnatts-CASE WHEN n.nspname||'.'||c.relname='private.retention_jobs' THEN 2 ELSE 0 END,'attributes',(SELECT jsonb_agg(CASE WHEN n.nspname||'.'||c.relname IN('public.marketplace_responses','public.marketplace_response_versions')
 AND a.attname='price_rsd' THEN to_jsonb(a)||jsonb_build_object('attnotnull',true) ELSE to_jsonb(a) END ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid AND NOT(n.nspname||'.'||c.relname='private.retention_jobs'
 AND a.attname=ANY(ARRAY['media_relation','media_asset_id'])))) ORDER BY c.oid::regclass::text),'[]'::jsonb) INTO actual FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m');

 IF actual IS DISTINCT FROM previous
 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_EXISTING_PHYSICAL_ATTRIBUTE_CHANGED';END IF;
 current_seals:=jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'exportProjectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),'sourceAttestations',(SELECT count(*) FROM private.closure_source_v5),
 'erasureAttestations',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'bindingsUnbound',private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL AND private.retention_need_binding() IS NULL AND private.retention_legal_consent_binding() IS NULL AND private.retention_agreement_binding() IS NULL AND private.retention_upload_binding() IS NULL AND private.retention_core_binding() IS NULL AND private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NULL AND private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NULL AND private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL,'bindingsChecked',12);
 FOREACH k IN ARRAY ARRAY['schemaDigest','sourceDigest','erasureDigest','exportProjectionDigest'] LOOP
  IF current_seals->>k IS NULL OR current_seals->>k !~ '^[a-f0-9]{64}$'
   OR current_seals->>k IS NOT DISTINCT FROM previous_seals->>k
  THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_LOCAL_SEAL_NOT_CHANGED' USING DETAIL=k;END IF;
 END LOOP;
END $physical$;
SELECT jsonb_build_object('status','OPERATIONAL_HOSTED_850_READBACK_PASS','routines',(SELECT count(*) FROM pg_proc WHERE pronamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace)),'relations',(SELECT count(*) FROM pg_class WHERE relnamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace) AND relkind IN('r','p','v','m','S','f')),'nativeRunId',49265610276,'nativeSourceSha','28de5f7e014b040c8394ec2122f59aa588273bd2','policyActivated',false,'physicalSha256',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(jsonb_build_object('relation',c.oid::regclass::text,'relnatts',c.relnatts,'attributes',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid)) ORDER BY c.oid::regclass::text),'[]'::jsonb) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m'))::text,'UTF8')),'hex'))||jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'exportProjectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),'sourceAttestations',(SELECT count(*) FROM private.closure_source_v5),
 'erasureAttestations',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'bindingsUnbound',private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL AND private.data_export_policy_binding() IS NULL AND private.retention_execution_binding() IS NULL AND private.retention_need_binding() IS NULL AND private.retention_legal_consent_binding() IS NULL AND private.retention_agreement_binding() IS NULL AND private.retention_upload_binding() IS NULL AND private.retention_core_binding() IS NULL AND private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NULL AND private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NULL AND private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL,'bindingsChecked',12) AS operational_hosted_readback;
NOTIFY pgrst,'reload schema';
COMMIT;
