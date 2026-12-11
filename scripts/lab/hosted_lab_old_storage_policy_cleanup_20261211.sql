-- LAB-only continuation after application cleanup and five baseline stages.
-- Eleven legacy application policies on the managed Storage table survived
-- because they did not depend directly on a dropped application function.
-- Their definitions are present in the saved LAB R01 catalog preimage.
BEGIN;
SET LOCAL lock_timeout = '5s';
DO $pre$ DECLARE actual text[]; expected text[] := ARRAY[
  'agreement_photo_no_client_delete_v5',
  'agreement_photo_no_client_insert_v5',
  'agreement_photo_no_client_update_v5',
  'agreement_voice_no_client_v1',
  'profile_media_delete_own',
  'profile_media_insert_own',
  'profile_media_select_own',
  'profile_media_update_own',
  'v5_media_no_client_delete',
  'v5_media_no_client_insert',
  'v5_media_no_client_update'
]; BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 5
    OR NOT EXISTS (SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage=5 AND source_sha256='d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d')
  THEN RAISE EXCEPTION 'LAB_STORAGE_POLICY_CLEANUP_WRONG_TARGET_OR_STAGE'; END IF;
  SELECT array_agg(pol.polname ORDER BY pol.polname) INTO actual
  FROM pg_policy pol JOIN pg_class c ON c.oid=pol.polrelid
  WHERE c.oid='storage.objects'::regclass;
  IF actual IS DISTINCT FROM (SELECT array_agg(x ORDER BY x) FROM unnest(expected) x)
  THEN RAISE EXCEPTION 'LAB_STORAGE_POLICY_SET_DRIFT'; END IF;
END $pre$;
DROP POLICY agreement_photo_no_client_delete_v5 ON storage.objects;
DROP POLICY agreement_photo_no_client_insert_v5 ON storage.objects;
DROP POLICY agreement_photo_no_client_update_v5 ON storage.objects;
DROP POLICY agreement_voice_no_client_v1 ON storage.objects;
DROP POLICY profile_media_delete_own ON storage.objects;
DROP POLICY profile_media_insert_own ON storage.objects;
DROP POLICY profile_media_select_own ON storage.objects;
DROP POLICY profile_media_update_own ON storage.objects;
DROP POLICY v5_media_no_client_delete ON storage.objects;
DROP POLICY v5_media_no_client_insert ON storage.objects;
DROP POLICY v5_media_no_client_update ON storage.objects;
COMMIT;
