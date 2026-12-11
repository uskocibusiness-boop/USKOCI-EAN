-- Public reference-only export for the next reproducible baseline. EWKB keeps
-- the exact frozen geometry and its digest, without JSON rounding on restore.
BEGIN READ ONLY;
DO $target$ BEGIN
 IF current_user<>'postgres' OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_M01_WRONG_TARGET'; END IF;
END $target$;
SELECT jsonb_build_object('schema','USKOCI_M01_REFERENCE_SNAPSHOT_V1','targetProjectRef','fvyqqudqvizjrxaflhex',
 'rows',coalesce(jsonb_agg(jsonb_build_object('sourceRef',source_ref,'countryCode',country_code,
  'localityType',locality_type,'provider',provider,'geometrySha256',geometry_sha256,
  'importedAt',imported_at,'boundaryEwkb',encode(extensions.ST_AsEWKB(boundary),'hex')) ORDER BY source_ref),'[]'::jsonb))
 AS public_reference_snapshot FROM private.locality_boundaries_v1;
COMMIT;
