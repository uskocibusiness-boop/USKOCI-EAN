BEGIN TRANSACTION READ ONLY;
SET LOCAL statement_timeout='30s';
SET LOCAL search_path=pg_catalog;
DO $target$ BEGIN IF current_user<>'postgres' OR current_database()<>'postgres' OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'WRONG_LAB'; END IF; END $target$;
SELECT jsonb_build_object('projectRef','fvyqqudqvizjrxaflhex','capturedAt',clock_timestamp(),'references',jsonb_build_object(
'work_taxonomy_categories',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.work_taxonomy_categories r),
'work_taxonomy_category_modes',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.work_taxonomy_category_modes r),
'work_taxonomy_control',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.work_taxonomy_control r),
'work_taxonomy_aliases',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.work_taxonomy_aliases r),
'work_taxonomy_relations',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.work_taxonomy_relations r),
'work_taxonomy_risk_rules',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.work_taxonomy_risk_rules r),
'need_fact_registry',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.need_fact_registry r),
'marketplace_config',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.marketplace_config r),
'location_market_configs',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.location_market_configs r),
'connection_policy_versions',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.connection_policy_versions r),
'publication_policy_bundles',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.publication_policy_bundles r),
'publication_policy_rule_refs',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.publication_policy_rule_refs r),
'taxonomy_match_scope_control_v1',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.taxonomy_match_scope_control_v1 r),
'rs_district_boundary',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.rs_district_boundary r),
'locality_boundaries_v1',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r)::text COLLATE "C"),'[]'::jsonb) FROM private.locality_boundaries_v1 r))) AS reference_capture,
(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY data_class),'[]'::jsonb) FROM private.closure_dataset_catalog_v5 r) AS closure_catalog,
(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name,'public',public,'fileSizeLimit',file_size_limit,'allowedMimeTypes',allowed_mime_types) ORDER BY id),'[]'::jsonb) FROM storage.buckets) AS storage_buckets;
ROLLBACK;
