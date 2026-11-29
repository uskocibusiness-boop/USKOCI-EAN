-- Run after the reviewed personal_agreement_period_privacy_coverage candidate
-- is converted to an approved, tested migration and applied to a test database.
-- Read-only regression check. It does not prove the whole closure/export flow;
-- run synthetic two-account execution tests before activating the policy.
do $test$
declare
  catalog jsonb;
  patch jsonb;
  aid uuid := '00000000-0000-4000-8000-000000000001';
  gid uuid := '00000000-0000-4000-8000-000000000002';
begin
  if not exists (
    select 1 from private.closure_dataset_catalog_v5
    where data_class = 'AGREEMENT_CORE'
      and 'private.agreement_personal_periods' = any(relations)
  ) then raise exception 'PERSONAL_PERIOD_CLOSURE_CATALOG_MISSING'; end if;

  if not ('private.agreement_personal_periods' = any(private.closure_redaction_relations_v5()))
     or private.closure_redaction_scope_v5('private.agreement_personal_periods') <> 't.account_id=$1'
  then raise exception 'PERSONAL_PERIOD_CLOSURE_SCOPE_UNSAFE'; end if;

  patch := private.closure_redaction_patch_v5(
    'private.agreement_personal_periods',
    jsonb_build_object('agreement_id',gid,'account_id',aid),
    aid,gid
  );
  if patch is distinct from '{"operation":"DELETE","patch":{}}'::jsonb
  then raise exception 'PERSONAL_PERIOD_ERASURE_PATCH_UNSAFE'; end if;

  catalog := private.data_export_dataset_catalog();
  if jsonb_array_length(catalog) <> 74
     or not exists (
       select 1 from jsonb_array_elements(catalog) as x
       where x->>'key' = 'personalAgreementPeriods'
         and x->>'ownershipFilter' =
           't.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)'
         and x->'fields' = '["agreementId","startsAt","endsAt","updatedAt"]'::jsonb
     )
  then raise exception 'PERSONAL_PERIOD_EXPORT_CATALOG_UNSAFE'; end if;

  if not exists (
    select 1 from pg_trigger
    where tgrelid='private.agreement_personal_periods'::regclass
      and tgname='agreement_personal_periods_closure_write_guard'
      and not tgisinternal
  ) then raise exception 'PERSONAL_PERIOD_WRITE_GUARD_MISSING'; end if;
end
$test$;
