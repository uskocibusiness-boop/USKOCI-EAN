-- USKOCI privacy readiness preflight. Read-only, privileged operator/developer use.
-- Run only on the intended environment; no user rows, identifiers or payloads returned.
-- This is a diagnostic, not activation or permission to delete. False means blocked.
select
 (select count(*) from private.legal_document_versions where is_active and retired_at is null and published_at<=statement_timestamp() and effective_at<=statement_timestamp()) as legal_active,
 (select count(*) from private.retention_policy_sets where retired_at is null and effective_at<=statement_timestamp()) as retention_active,
 (select count(*) from private.retention_policy_rules r join private.retention_policy_sets p on p.id=r.policy_id where p.retired_at is null and p.effective_at<=statement_timestamp()) as active_rules,
 (select count(*) from private.retention_data_classes where active and required) as required_classes,
 (select count(*) from private.processor_map_sets where retired_at is null and effective_at<=statement_timestamp()) as active_processor_maps,
 private.retention_ai_source_ready() as ai_source_ready,
 private.retention_execution_binding() is not null as retention_binding_ready,
 private.closure_binding_v5() is not null as retained_closure_binding_ready,
 private.closure_erasure_binding_v5() is not null as erasure_binding_ready,
 private.data_export_policy_binding() is not null as export_binding_ready,
 private.closure_source_digest_v5() as current_closure_digest,
 (select sha256 from private.closure_source_v5 where singleton) as retained_closure_digest,
 (select sha256 from private.closure_erasure_source_v5 where singleton) as erasure_closure_digest,
 (select count(*) from private.closure_dataset_catalog_v5) as closure_classes,
 (select count(*) from private.closure_dataset_catalog_v5 c cross join lateral unnest(c.relations) r) as closure_relation_entries,
 (select count(*) from private.closure_dataset_catalog_v5 c cross join lateral unnest(c.relations) r where to_regclass(r) is null) as missing_closure_relations,
 jsonb_array_length(private.data_export_dataset_catalog()) as export_datasets,
 (select count(*) from private.account_closure_requests where state='BLOCKED') as blocked_closure_requests;
