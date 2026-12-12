-- The pinned supported platform initializes Vault 0.3.2 while this reviewed
-- application cohort requires 0.3.1. Recreate only the empty extension in this
-- job's own pristine disposable stack. The platform-only preparation uses
-- its local supabase_admin role; all application SQL still uses non-superuser
-- postgres. No hosted execution, CASCADE, managed-setting override or secret
-- value read is permitted.
BEGIN;
SET LOCAL search_path = pg_catalog;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

DO $guard$
BEGIN
  IF current_setting('uskoci.r01.bootstrap', true) IS DISTINCT FROM 'LOCAL_ONLY'
     OR current_database() <> 'postgres' OR current_user <> 'supabase_admin'
     OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = current_user AND rolsuper)
     OR inet_server_addr() IS NULL
     OR inet_server_addr() NOT IN ('127.0.0.1'::inet, '::1'::inet)
     OR inet_server_port() IS DISTINCT FROM 5432
     OR current_setting('server_version_num')::integer / 10000 <> 17
     OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'postgres' AND NOT rolsuper)
     OR NOT EXISTS (
       SELECT 1 FROM pg_settings s JOIN pg_roles r ON r.rolname = s.setting
       WHERE s.name = 'supautils.privileged_role' AND s.setting = 'supabase_privileged_role'
         AND s.context = 'sighup' AND pg_has_role('postgres', r.oid, 'USAGE')
     )
  THEN RAISE EXCEPTION 'FRESH_EMPTY_VAULT_TARGET_REFUSED'; END IF;
  IF NOT EXISTS (
       SELECT 1 FROM pg_extension e JOIN pg_namespace n ON n.oid = e.extnamespace
       WHERE e.extname = 'supabase_vault' AND e.extversion = '0.3.2' AND n.nspname = 'vault'
     ) OR NOT EXISTS (
       SELECT 1 FROM pg_available_extension_versions WHERE name = 'supabase_vault' AND version = '0.3.1'
     ) OR to_regclass('vault.secrets') IS NULL
     OR to_regclass('auth.users') IS NULL OR to_regclass('storage.objects') IS NULL
  THEN RAISE EXCEPTION 'FRESH_EMPTY_VAULT_PLATFORM_UNCONFIRMED'; END IF;
  IF EXISTS (
       SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
       WHERE n.nspname IN ('public', 'private', 'rls_private') AND c.relkind IN ('r','p','v','m','f','S','c')
         AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_class'::regclass
           AND d.objid = c.oid AND d.refclassid = 'pg_extension'::regclass AND d.deptype = 'e')
     ) OR EXISTS (
       SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
       WHERE n.nspname IN ('public', 'private', 'rls_private')
         AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_proc'::regclass
           AND d.objid = p.oid AND d.refclassid = 'pg_extension'::regclass AND d.deptype = 'e')
     )
  THEN RAISE EXCEPTION 'FRESH_EMPTY_VAULT_APPLICATION_NOT_EMPTY'; END IF;
END;
$guard$;

LOCK TABLE auth.users, storage.objects, vault.secrets IN ACCESS EXCLUSIVE MODE;
DO $empty$
BEGIN
  IF EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
     OR EXISTS (SELECT 1 FROM storage.buckets) OR EXISTS (SELECT 1 FROM vault.secrets)
  THEN RAISE EXCEPTION 'FRESH_EMPTY_VAULT_PERSONAL_OR_SECRET_DATA_PRESENT'; END IF;
END;
$empty$;

-- RESTRICT refuses any outside dependency; a refusal rolls back the original
-- extension intact. This is not a downgrade procedure for an existing database.
DROP EXTENSION supabase_vault RESTRICT;
CREATE EXTENSION supabase_vault WITH SCHEMA vault VERSION '0.3.1';

DO $readback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_extension e JOIN pg_namespace n ON n.oid = e.extnamespace
       WHERE e.extname = 'supabase_vault' AND e.extversion = '0.3.1' AND n.nspname = 'vault')
     OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
     OR EXISTS (SELECT 1 FROM storage.buckets) OR EXISTS (SELECT 1 FROM vault.secrets)
  THEN RAISE EXCEPTION 'FRESH_EMPTY_VAULT_VERSION_READBACK_FAILED'; END IF;
END;
$readback$;
SELECT jsonb_build_object('status', 'OWN_EMPTY_LOCAL_VAULT_031_PREPARED',
  'previousVersion', '0.3.2', 'installedVersion', '0.3.1', 'schema', 'vault',
  'authUsers', (SELECT count(*) FROM auth.users), 'storageObjects', (SELECT count(*) FROM storage.objects),
  'storageBuckets', (SELECT count(*) FROM storage.buckets), 'vaultSecretCount', (SELECT count(*) FROM vault.secrets),
  'dropBehavior', 'RESTRICT', 'databaseRole', current_user, 'serverAddress', inet_server_addr()::text);
COMMIT;
