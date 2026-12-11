-- LAB-only overlay for the former fvyqqudqvizjrxaflhex project.
-- Never apply this to DEV or a public production project. The caller must
-- verify the Supabase project ref before submitting this migration.
-- Structural preimage is stored outside Git in USKOCI-LAB-SCHEMA-BACKUP-20261211.
DO $lab_preflight$
BEGIN
  IF EXISTS (SELECT 1 FROM auth.users)
     OR EXISTS (SELECT 1 FROM storage.objects)
     OR EXISTS (SELECT 1 FROM cron.job WHERE active) THEN
    RAISE EXCEPTION 'LAB isolation requires empty Auth/Storage and inactive Cron';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger t
    WHERE t.tgrelid = 'public.notification_deliveries'::regclass
      AND t.tgname = 'trg_wake_push_on_delivery'
      AND NOT t.tgisinternal
  ) THEN
    RAISE EXCEPTION 'Expected push wake trigger is absent; inspect LAB before proceeding';
  END IF;
END
$lab_preflight$;

CREATE SCHEMA IF NOT EXISTS uskoci_lab;
REVOKE ALL ON SCHEMA uskoci_lab FROM PUBLIC, anon, authenticated;
CREATE TABLE IF NOT EXISTS uskoci_lab.environment_marker (
  project_ref text PRIMARY KEY,
  purpose text NOT NULL,
  marked_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON uskoci_lab.environment_marker FROM PUBLIC, anon, authenticated;
INSERT INTO uskoci_lab.environment_marker (project_ref, purpose)
VALUES ('fvyqqudqvizjrxaflhex', 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
ON CONFLICT (project_ref) DO UPDATE SET purpose = EXCLUDED.purpose;

-- A synthetic insert into notification_deliveries must never wake the live
-- Edge push transport. The original trigger definition is in the backup.
ALTER TABLE public.notification_deliveries
  DISABLE TRIGGER trg_wake_push_on_delivery;
