-- SQL-M01 reference preparation. No account, request, address or personal
-- position is stored here. Each OSM geometry is immutable until a separately
-- reviewed reference-data migration; a later lookup cannot widen an area.
CREATE TABLE private.locality_boundaries_v1 (
  source_ref text PRIMARY KEY CHECK (source_ref ~ '^osm:(node|way|relation):[1-9][0-9]{0,19}$'),
  country_code text NOT NULL CHECK (country_code='RS'),
  locality_type text NOT NULL CHECK (locality_type IN ('city','town','village','municipality','administrative')),
  boundary extensions.geometry(MultiPolygon,4326) NOT NULL,
  geometry_sha256 text NOT NULL CHECK (geometry_sha256 ~ '^[0-9a-f]{64}$'),
  provider text NOT NULL DEFAULT 'LOCATIONIQ_OSM_LOOKUP' CHECK (provider='LOCATIONIQ_OSM_LOOKUP'),
  imported_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT locality_boundary_valid CHECK (extensions.ST_IsValid(boundary) AND NOT extensions.ST_IsEmpty(boundary))
);
COMMENT ON TABLE private.locality_boundaries_v1 IS
 'Public OSM locality reference geometry only. No account/Need relationship, private location, query, provider token or model content. Source: LocationIQ exact OSM lookup, unsimplified geometry. No personal export/erasure row.';
ALTER TABLE private.locality_boundaries_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.locality_boundaries_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.rpc_read_locality_boundaries_service(p_source_refs text[])
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501'; END IF;
 IF p_source_refs IS NULL OR cardinality(p_source_refs)>200 OR EXISTS (
   SELECT 1 FROM unnest(p_source_refs) v WHERE v IS NULL OR v !~ '^osm:(node|way|relation):[1-9][0-9]{0,19}$') THEN
   RAISE EXCEPTION 'LOCALITY_REFERENCE_INVALID' USING ERRCODE='22023';
 END IF;
 RETURN (SELECT coalesce(jsonb_agg(source_ref ORDER BY source_ref),'[]'::jsonb)
   FROM private.locality_boundaries_v1 WHERE source_ref=ANY(p_source_refs));
END $function$;
REVOKE ALL ON FUNCTION public.rpc_read_locality_boundaries_service(text[]) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_read_locality_boundaries_service(text[]) TO service_role;

CREATE OR REPLACE FUNCTION public.rpc_store_locality_boundary_service(
 p_source_ref text,p_country_code text,p_locality_type text,p_geometry jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE g extensions.geometry; digest_value text; existing private.locality_boundaries_v1;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501'; END IF;
 IF p_source_ref IS NULL OR p_source_ref !~ '^osm:(node|way|relation):[1-9][0-9]{0,19}$'
  OR p_country_code IS DISTINCT FROM 'RS' OR p_locality_type IS NULL
  OR p_locality_type NOT IN ('city','town','village','municipality','administrative')
  OR jsonb_typeof(p_geometry) IS DISTINCT FROM 'object'
  OR p_geometry-ARRAY['type','coordinates']<>'{}'::jsonb
  OR NOT (p_geometry ?& ARRAY['type','coordinates'])
  OR coalesce(p_geometry->>'type','') NOT IN ('Polygon','MultiPolygon')
  OR octet_length(p_geometry::text)>2097152 THEN
  RAISE EXCEPTION 'LOCALITY_REFERENCE_INVALID' USING ERRCODE='22023';
 END IF;
 BEGIN g:=extensions.ST_GeomFromGeoJSON(p_geometry);
 EXCEPTION WHEN OTHERS THEN RAISE EXCEPTION 'LOCALITY_GEOMETRY_INVALID' USING ERRCODE='22023'; END;
 IF g IS NULL OR extensions.ST_SRID(g)<>4326 OR extensions.ST_NDims(g)<>2
  OR extensions.ST_GeometryType(g) NOT IN ('ST_Polygon','ST_MultiPolygon')
  OR extensions.ST_IsEmpty(g) OR NOT extensions.ST_IsValid(g)
  OR extensions.ST_NPoints(g)>100000
  OR extensions.ST_XMin(g::extensions.box3d)< -180 OR extensions.ST_XMax(g::extensions.box3d)>180
  OR extensions.ST_YMin(g::extensions.box3d)< -90 OR extensions.ST_YMax(g::extensions.box3d)>90 THEN
  RAISE EXCEPTION 'LOCALITY_GEOMETRY_INVALID' USING ERRCODE='22023';
 END IF;
 g:=extensions.ST_Multi(g);
 digest_value:=encode(extensions.digest(extensions.ST_AsEWKB(g),'sha256'),'hex');
 INSERT INTO private.locality_boundaries_v1(source_ref,country_code,locality_type,boundary,geometry_sha256)
 VALUES(p_source_ref,p_country_code,p_locality_type,g,digest_value) ON CONFLICT(source_ref) DO NOTHING;
 SELECT * INTO existing FROM private.locality_boundaries_v1 WHERE source_ref=p_source_ref;
 IF existing.geometry_sha256 IS DISTINCT FROM digest_value
  OR existing.country_code IS DISTINCT FROM p_country_code OR existing.locality_type IS DISTINCT FROM p_locality_type THEN
  RAISE EXCEPTION 'LOCALITY_REFERENCE_CHANGED' USING ERRCODE='22023';
 END IF;
 RETURN jsonb_build_object('sourceRef',p_source_ref,'ready',true);
END $function$;
REVOKE ALL ON FUNCTION public.rpc_store_locality_boundary_service(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_store_locality_boundary_service(text,text,text,jsonb) TO service_role;
