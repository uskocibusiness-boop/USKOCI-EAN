BEGIN READ ONLY;

DO $m02_postflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF to_regclass('private.dispatch_match_facts_v1') IS NULL
  OR to_regclass('private.dispatch_publications_v1') IS NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NULL
  OR EXISTS(SELECT 1 FROM jsonb_array_elements('[{"name":"private.dispatch_match_fact_sources_v1","md5":"1b885a6ee75c61895fc8e8438c793e44"},{"name":"private.dispatch_match_fact_project_v1","md5":"766182f016675ae02f20d6c3e956dedb"},{"name":"private.dispatch_match_fact_key_v1","md5":"89ffaa09210dfdc7dcf399e73657928f"},{"name":"private.dispatch_match_fact_capture_v1","md5":"c626a23138a7172a9c2accdbdd3d325a"},{"name":"private.dispatch_match_fact_backfill_v1","md5":"5a9fc82f793ba0e3ed2e402f90882ec8"},{"name":"private.dispatch_match_fact_rows_v1","md5":"cd6c8bc527c8878c661c059cf05cf137"},{"name":"private.dispatch_match_current_rows_v1","md5":"04e58243f886a77e1082bf8b476a8ead"},{"name":"private.taxonomy_need_inputs_v3","md5":"2c2f347dffbcf5dae7500768d48889f5"},{"name":"private.taxonomy_scope_fit_facts_v3","md5":"a8a7455fca23d24e775c3fb47fad10e4"},{"name":"private.taxonomy_scope_fit_v2","md5":"6b613ede47f97f83d4b6b35820d33f7d"},{"name":"private.worker_calendar_source_v1","md5":"e9c04bd9078b35cc36f45082bce60182"},{"name":"private.worker_calendar_conflict_context_v1","md5":"a8bbbe4769f40c3da351343786821e9d"},{"name":"private.worker_need_geo_context_v1","md5":"c3a0e05192c176ffb55054ec2a1c32ad"},{"name":"private.worker_need_time_context_v1","md5":"5e1d400c3cf8016842f6b18f07e6c841"},{"name":"private.worker_need_fit_context_v1","md5":"9ffc86c12070ac44e26e3261d8ad1a01"},{"name":"private.account_visibility_world_from_lineage_v1","md5":"edab4aa248346c9865d3c519b1ebc226"},{"name":"private.worker_need_fit_v1","md5":"8e6b890e50c8f346a21d161192be0986"},{"name":"private.worker_need_geo_area_v1","md5":"70bf7954c01277b3b8f375d35005f346"},{"name":"private.worker_need_time_tier_v1","md5":"de4405065e182c6f11b485eaabe58a21"},{"name":"private.worker_calendar_conflict","md5":"682590769142a874f7f6d813601d6b64"},{"name":"private.account_visibility_world","md5":"0310a959d0f3f2b8ca79d3543cc8f03d"},{"name":"private.dispatch_reference_guard_v1","md5":"d6245019bad09fa03ac5990625e47a8d"},{"name":"private.dispatch_matching_contract_v1","md5":"fe0814f5d894fb753c86a7565b093b63"},{"name":"private.dispatch_publication_task_v1","md5":"b36559f8d7d86cf7f3fe2d908a5d29bc"},{"name":"private.capture_dispatch_publication_v1","md5":"da6dfa2b52c98d69f95ae9bf3dc3688f"},{"name":"private.dispatch_publication_inputs_v1","md5":"cf085f67483df593643a3b4452fea3db"},{"name":"private.dispatch_publication_profile_chunk_v1","md5":"98392d1eb9cb53b163e547a239a3e1da"},{"name":"private.worker_need_fit_asof_batch_v1","md5":"40008c32920e92a3a139088ad9c5d80f"},{"name":"private.prepare_dispatch_audience_chunk_v1","md5":"72e67f4bb7608e997dd62adc085f6bc2"},{"name":"private.stop_dispatch_publication_v1","md5":"4343d40c731044c3e1fae2724005de41"},{"name":"private.dispatch_cheap_candidate_admitted","md5":"3108a17a81b2239d4ca855a552cceaf1"},{"name":"private.enqueue_dispatch","md5":"a81db0846418393b5635b0361ac6e4b7"},{"name":"private.enqueue_on_need_change","md5":"43ebc8f9100a3e32eacf1fa57d257dad"},{"name":"private.dispatch_candidates_v2","md5":"70b6e637165a2bbcd055948e45754d07"},{"name":"private.dispatch_next_wave","md5":"6406a5270861c7adfb2c51a96c9971d9"},{"name":"private.dispatch_match_fact_gc_v1","md5":"f90627f3bb73657ab3659f65d7e0fe86"},{"name":"private.closure_redaction_relations_v5","md5":"49d8397f0f8968044191a8ad34aa8d04"},{"name":"private.closure_redaction_scope_v5","md5":"ce1841883addafe5e8fca225ee3a27b9"},{"name":"private.closure_redaction_patch_v5","md5":"44ac8cf819705e1d28d2ff9d17cb12b0"},{"name":"public.rpc_redact_account_closure_step_service","md5":"d928b220bc3a6db36e70bee7c80691e3"},{"name":"private.data_export_dataset_catalog","md5":"be484aa4f66ee84bfdfbfa11865a6319"},{"name":"private.data_export_snapshot","md5":"cca6069b1cc304c3b8ba4d778c4dfc3e"},{"name":"private.data_export_policy_binding","md5":"c7db43a70eb279ce95b09d75088f6d19"}]'::jsonb) x
   LEFT JOIN pg_proc p ON p.oid=to_regproc(x->>'name')
   WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'md5')
 THEN RAISE EXCEPTION 'M02_FORWARD_DEFINITION_DRIFT'; END IF;
 IF NOT (private.closure_redaction_relations_v5() @> ARRAY[
   'private.dispatch_match_facts_v1','private.dispatch_publications_v1',
   'private.dispatch_publication_members_v1'])
  OR (SELECT count(*) FROM jsonb_array_elements(private.data_export_dataset_catalog()))<>79
  OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(private.data_export_dataset_catalog()) x
   WHERE x->>'key'='dispatchMatchingFacts')
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'M02_R10_COMPOSITION_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES
  ('private.dispatch_match_facts_v1'::regclass),
  ('private.dispatch_publications_v1'::regclass),
  ('private.dispatch_publication_members_v1'::regclass)) v(rel)
  WHERE NOT (SELECT relrowsecurity FROM pg_class WHERE oid=v.rel))
 THEN RAISE EXCEPTION 'M02_RLS_DISABLED'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES
  ('private.dispatch_match_facts_v1'::regclass),
  ('private.dispatch_publications_v1'::regclass),
  ('private.dispatch_publication_members_v1'::regclass)) v(rel)
  JOIN pg_class c ON c.oid=v.rel
  WHERE c.relacl::text LIKE '%anon=%'
   OR c.relacl::text LIKE '%authenticated=%'
   OR c.relacl::text LIKE '%service_role=%')
 THEN RAISE EXCEPTION 'M02_PRIVATE_RELATION_GRANT_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('["private.dispatch_match_fact_sources_v1","private.dispatch_match_fact_project_v1","private.dispatch_match_fact_key_v1","private.dispatch_match_fact_capture_v1","private.dispatch_match_fact_backfill_v1","private.dispatch_match_fact_rows_v1","private.dispatch_match_current_rows_v1","private.taxonomy_need_inputs_v3","private.taxonomy_scope_fit_facts_v3","private.worker_calendar_source_v1","private.worker_calendar_conflict_context_v1","private.worker_need_geo_context_v1","private.worker_need_time_context_v1","private.worker_need_fit_context_v1","private.account_visibility_world_from_lineage_v1","private.dispatch_reference_guard_v1","private.dispatch_matching_contract_v1","private.dispatch_publication_task_v1","private.capture_dispatch_publication_v1","private.dispatch_publication_inputs_v1","private.dispatch_publication_profile_chunk_v1","private.worker_need_fit_asof_batch_v1","private.prepare_dispatch_audience_chunk_v1","private.stop_dispatch_publication_v1","private.dispatch_match_fact_gc_v1"]'::jsonb) x
  JOIN pg_proc p ON p.oid=to_regproc(trim(both '"' from x::text))
  WHERE has_function_privilege('anon',p.oid,'EXECUTE')
   OR has_function_privilege('authenticated',p.oid,'EXECUTE')
   OR has_function_privilege('service_role',p.oid,'EXECUTE'))
 THEN RAISE EXCEPTION 'M02_PRIVATE_FUNCTION_GRANT_DRIFT'; END IF;
 IF (SELECT pg_get_triggerdef(oid) FROM pg_trigger
   WHERE tgrelid='public.needs'::regclass AND tgname='needs_enqueue_dispatch'
    AND NOT tgisinternal)
  IS DISTINCT FROM 'CREATE TRIGGER needs_enqueue_dispatch AFTER INSERT OR UPDATE OF status, revision, remaining_search_closed_at ON public.needs FOR EACH ROW EXECUTE FUNCTION private.enqueue_on_need_change()'
 THEN RAISE EXCEPTION 'M02_PUBLICATION_TRIGGER_DRIFT'; END IF;
END $m02_postflight$;
SELECT 'M02_DURABLE_POSTFLIGHT_PASS' AS status;
COMMIT;
