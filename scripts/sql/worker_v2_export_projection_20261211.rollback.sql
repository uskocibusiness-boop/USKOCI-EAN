-- SOURCE ONLY: rollback companion for the R10 export segment in
-- worker_v2_review_activation_integrated_20261211.candidate.sql.
-- Restores only data_export_worker_candidate_v5; this is NOT a rollback of
-- Worker review/Save/activation. Compose it with their exact preimages in the
-- final atomic rollback, with closed R10 gates and source rebaseline checks.
-- The original definition is copied exactly from the captured DEV snapshot.
-- No data, policy, source certificate, readiness pin or grant is rewritten.
DO $source_only$ BEGIN
  RAISE EXCEPTION 'WORKER_V2_EXPORT_ROLLBACK_SOURCE_ONLY_R10_REQUIRED';
END $source_only$;

BEGIN;
DO $worker_export_rollback_preflight$ BEGIN
  IF md5(pg_get_functiondef('private.data_export_worker_candidate_v5(jsonb)'::regprocedure))
      IS DISTINCT FROM '01ce86010f5c31e1ab1e0c7f9825b1fd' THEN
    RAISE EXCEPTION 'WORKER_V2_EXPORT_ROLLBACK_PREIMAGE_MISMATCH';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM pg_proc p
      WHERE p.oid='private.data_export_worker_candidate_v5(jsonb)'::regprocedure
        AND p.proowner='postgres'::regrole
        AND p.proacl::text='{postgres=X/postgres}'
        AND NOT p.prosecdef AND NOT p.proisstrict AND p.provolatile='i'
        AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) THEN
    RAISE EXCEPTION 'WORKER_V2_EXPORT_ROLLBACK_METADATA_MISMATCH';
  END IF;
END $worker_export_rollback_preflight$;

CREATE OR REPLACE FUNCTION private.data_export_worker_candidate_v5(v jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select jsonb_build_object('displayName',private.data_export_scalar_v5(v->'displayName','string'),'bio',private.data_export_scalar_v5(v->'bio','string'),'skills',private.data_export_array_v5(v->'skills','string'),'tools',private.data_export_array_v5(v->'tools','string'),'licenses',private.data_export_array_v5(v->'licenses','string'),'vehicles',private.data_export_array_v5(v->'vehicles','string'),'teamCapacity',private.data_export_scalar_v5(v->'teamCapacity','number'),'workAreas',private.data_export_worker_areas_v5(v->'workAreas'),'location',jsonb_build_object('operatingCountryCode',private.data_export_scalar_v5(v#>'{location,operatingCountryCode}','string'),'city',private.data_export_scalar_v5(v#>'{location,city}','string'),'radiusKm',private.data_export_scalar_v5(v#>'{location,radiusKm}','number'),'approximatePosition',jsonb_build_object('latitude',private.data_export_scalar_v5(v#>'{location,approximatePosition,latitude}','number'),'longitude',private.data_export_scalar_v5(v#>'{location,approximatePosition,longitude}','number'))),'availability',jsonb_build_object('timezone',private.data_export_scalar_v5(v#>'{availability,timezone}','string'),'availableNow',private.data_export_scalar_v5(v#>'{availability,availableNow}','boolean'),'rules',coalesce((select jsonb_agg(jsonb_build_object('id',private.data_export_scalar_v5(x->'id','string'),'startTime',private.data_export_scalar_v5(x->'startTime','string'),'endTime',private.data_export_scalar_v5(x->'endTime','string'),'startsOn',private.data_export_scalar_v5(x->'startsOn','string'),'endsOn',private.data_export_scalar_v5(x->'endsOn','string'),'label',private.data_export_scalar_v5(x->'label','string'),'active',private.data_export_scalar_v5(x->'active','boolean'),'weekdays',private.data_export_array_v5(x->'weekdays','number')) order by ordinal) from jsonb_array_elements(case when jsonb_typeof(v#>'{availability,rules}')='array' then v#>'{availability,rules}' else '[]'::jsonb end) with ordinality as a(x,ordinal) where jsonb_typeof(x)='object'),'[]'::jsonb),'windows',coalesce((select jsonb_agg(jsonb_build_object('id',private.data_export_scalar_v5(x->'id','string'),'startsAt',private.data_export_scalar_v5(x->'startsAt','string'),'endsAt',private.data_export_scalar_v5(x->'endsAt','string'),'state',private.data_export_scalar_v5(x->'state','string'),'label',private.data_export_scalar_v5(x->'label','string')) order by ordinal) from jsonb_array_elements(case when jsonb_typeof(v#>'{availability,windows}')='array' then v#>'{availability,windows}' else '[]'::jsonb end) with ordinality as a(x,ordinal) where jsonb_typeof(x)='object'),'[]'::jsonb))) $function$;

DO $worker_export_rollback_postflight$ BEGIN
  IF md5(pg_get_functiondef('private.data_export_worker_candidate_v5(jsonb)'::regprocedure))
      IS DISTINCT FROM 'dab482e2cf98b49813d13e79e9898db2' THEN
    RAISE EXCEPTION 'WORKER_V2_EXPORT_ROLLBACK_POSTIMAGE_MISMATCH';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM pg_proc p
      WHERE p.oid='private.data_export_worker_candidate_v5(jsonb)'::regprocedure
        AND p.proowner='postgres'::regrole
        AND p.proacl::text='{postgres=X/postgres}'
        AND NOT p.prosecdef AND NOT p.proisstrict AND p.provolatile='i'
        AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) THEN
    RAISE EXCEPTION 'WORKER_V2_EXPORT_ROLLBACK_METADATA_MISMATCH';
  END IF;
END $worker_export_rollback_postflight$;
COMMIT;
