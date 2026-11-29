-- Regression diagnostic for new personal agreement periods. Read only; no personal values.
-- A false coverage flag must be resolved or justified by a reviewed alternative before release.
-- Text search is a direct-reference diagnostic, not proof of semantic coverage.
select
 (select count(*) from private.agreement_personal_periods) as personal_period_rows,
 exists(select 1 from private.closure_dataset_catalog_v5 c cross join lateral unnest(c.relations) r where r='private.agreement_personal_periods') as personal_period_closure_catalog,
 strpos(pg_get_functiondef('private.closure_redaction_relations_v5()'::regprocedure),'agreement_personal_periods')>0 as personal_period_erasure_catalog,
 strpos(pg_get_functiondef('private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)'::regprocedure),'agreement_personal_periods')>0 as personal_period_export_projection,
 (select count(*) from pg_constraint where conrelid='private.agreement_personal_periods'::regclass and contype='f' and confrelid='public.app_accounts'::regclass) as account_fk_count,
 (select count(*) from pg_trigger where tgrelid='private.agreement_personal_periods'::regclass and not tgisinternal) as custom_triggers;
