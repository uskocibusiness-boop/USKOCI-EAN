-- LOCAL-ONLY CANDIDATE. Do not apply on DEV or register as a migration until
-- exact-preimage, two-account closure/export, rollback and digest review pass.
-- Extend the existing account closure and export projections for each party's
-- private agreement period. This migration does not activate a privacy policy
-- or repin any source digest.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '30s';

do $migration$
declare
  d text;
  old_text text;
  new_text text;
  predecessor record;
begin
  if to_regclass('private.agreement_personal_periods') is null
     or to_regclass('private.closure_dataset_catalog_v5') is null then
    raise exception 'PERSONAL_PERIOD_PREDECESSOR_MISSING';
  end if;
  if exists (
    select 1 from private.closure_dataset_catalog_v5
    where 'private.agreement_personal_periods' = any(relations)
  ) then
    raise exception 'PERSONAL_PERIOD_ALREADY_CATALOGED';
  end if;
  -- Exact DEV predecessors inspected on 29.11.2026. A changed definition
  -- needs a fresh semantic review, even if its insertion marker still exists.
  for predecessor in select * from (values
    ('private.closure_redaction_relations_v5()','102e417ab6d52ab0eec421a8bda5c0c4'),
    ('private.closure_redaction_scope_v5(text)','81dbe706544b14990da7fe2bebb6bbb2'),
    ('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','4dc63d33c8d69482f3ea883be75d9817'),
    ('private.data_export_dataset_catalog()','91ca08529dad0631846463ee68c5181c'),
    ('private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)','229bae101282b7e283a658da9a2ca597'),
    ('private.data_export_policy_binding()','21ae94d4425396da941359cd834913fb'),
    ('public.rpc_clear_my_agreement_period(uuid)','af4883557f14c8bca9fb09fa7efa0b79'),
    ('public.rpc_get_my_agreement_periods(timestamptz,timestamptz)','728edbf6cc0695a05f6ee7fd717e4dbf')
  ) as x(signature,source_md5) loop
    if (select md5(replace(prosrc,E'\r\n',E'\n')) from pg_proc
        where oid=to_regprocedure(predecessor.signature))
        is distinct from predecessor.source_md5
    then raise exception 'PERSONAL_PERIOD_PREDECESSOR_DRIFT: %', predecessor.signature; end if;
  end loop;

  -- The executor admits only listed relations, then uses the account-id scope
  -- and DELETE patch. Never derive the scope from agreement membership: that
  -- would also erase the other party's private period.
  d := pg_get_functiondef('private.closure_redaction_relations_v5()'::regprocedure);
  old_text := '''private.agreement_location_points''';
  new_text := '''private.agreement_personal_periods'',''private.agreement_location_points''';
  if length(d)-length(replace(d,old_text,'')) <> length(old_text) then raise exception 'PERSONAL_PERIOD_RELATION_DRIFT'; end if;
  execute replace(d,old_text,new_text);

  d := pg_get_functiondef('private.closure_redaction_scope_v5(text)'::regprocedure);
  old_text := '''private.data_export_artifacts''';
  new_text := '''private.agreement_personal_periods'',''private.data_export_artifacts''';
  if length(d)-length(replace(d,old_text,'')) <> length(old_text) then raise exception 'PERSONAL_PERIOD_SCOPE_DRIFT'; end if;
  execute replace(d,old_text,new_text);

  d := pg_get_functiondef('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)'::regprocedure);
  old_text := '''private.data_export_artifacts'',''public.notification_push_attempts''';
  new_text := '''private.agreement_personal_periods'',''private.data_export_artifacts'',''public.notification_push_attempts''';
  if length(d)-length(replace(d,old_text,'')) <> length(old_text) then raise exception 'PERSONAL_PERIOD_PATCH_DRIFT'; end if;
  execute replace(d,old_text,new_text);

  update private.closure_dataset_catalog_v5
  set relations = array_append(relations,'private.agreement_personal_periods')
  where data_class = 'AGREEMENT_CORE';
  if not found then raise exception 'PERSONAL_PERIOD_CLASS_MISSING'; end if;

  -- Export is opt-in by field in the current 73-dataset policy contract. The
  -- new dataset is owner-scoped; the agreement participant filter is a second
  -- consistency check, not a way to include the peer's period.
  d := pg_get_functiondef('private.data_export_dataset_catalog()'::regprocedure);
  old_text := 'private.closure_taxonomy_export_catalog_v1() ||';
  new_text := 'private.closure_taxonomy_export_catalog_v1() || ''[{"key":"personalAgreementPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}]''::jsonb ||';
  if length(d)-length(replace(d,old_text,'')) <> length(old_text) then raise exception 'PERSONAL_PERIOD_EXPORT_CATALOG_DRIFT'; end if;
  execute replace(d,old_text,new_text);

  d := pg_get_functiondef('private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)'::regprocedure);
  old_text := 'select ''calendar'' as key';
  new_text := 'select ''personalAgreementPeriods'' as key,jsonb_build_object(''agreementId'',t.agreement_id,''startsAt'',t.starts_at,''endsAt'',t.ends_at,''updatedAt'',t.updated_at) as value from private.agreement_personal_periods t join public.agreements a on a.id=t.agreement_id and p_account_id in(a.requester_account_id,a.worker_account_id) where t.account_id=p_account_id' || E'\nunion all\n' || 'select ''calendar'' as key';
  if length(d)-length(replace(d,old_text,'')) <> length(old_text) then raise exception 'PERSONAL_PERIOD_EXPORT_SNAPSHOT_DRIFT'; end if;
  execute replace(d,old_text,new_text);

  d := pg_get_functiondef('private.data_export_policy_binding()'::regprocedure);
  old_text := 'jsonb_array_length(m->''datasets'')<>73';
  new_text := 'jsonb_array_length(m->''datasets'')<>74';
  if length(d)-length(replace(d,old_text,'')) <> length(old_text) then raise exception 'PERSONAL_PERIOD_EXPORT_BINDING_DRIFT'; end if;
  execute replace(d,old_text,new_text);

  d := pg_get_functiondef('public.rpc_clear_my_agreement_period(uuid)'::regprocedure);
  old_text := 'DELETE FROM private.agreement_personal_periods';
  new_text := 'PERFORM private.closure_assert_open(v_uid, NULL);' || E'\n  ' || old_text;
  if length(d)-length(replace(d,old_text,'')) <> length(old_text) then raise exception 'PERSONAL_PERIOD_CLEAR_DRIFT'; end if;
  execute replace(d,old_text,new_text);

  d := pg_get_functiondef('public.rpc_get_my_agreement_periods(timestamptz,timestamptz)'::regprocedure);
  old_text := 'SELECT coalesce(jsonb_agg';
  new_text := 'IF private.closure_account_restricted(v_uid) THEN RAISE EXCEPTION ''ACCOUNT_CLOSING'' USING errcode = ''42501''; END IF;' || E'\n  ' || old_text;
  if length(d)-length(replace(d,old_text,'')) <> length(old_text) then raise exception 'PERSONAL_PERIOD_READ_DRIFT'; end if;
  execute replace(d,old_text,new_text);
end
$migration$;

create trigger agreement_personal_periods_closure_write_guard
before insert or update on private.agreement_personal_periods
for each row execute function private.closure_guard_owned_write('ACCOUNT','account_id');

-- No active policy or digest is changed. Existing fail-closed bindings remain
-- closed pending review of all later schema/function drift and legal material.
commit;
