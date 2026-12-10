CREATE OR REPLACE FUNCTION public.rpc_admit_account_lineage_service(p_account_id uuid, p_lineage text, p_reason text, p_source_ref text, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_current private.account_lineage_v5;
  v_next integer;
begin
  if p_account_id is null or p_lineage is null or p_reason is null or p_source_ref is null
     or p_expected_revision is null or p_expected_revision < 0 then
    raise exception 'ACCOUNT_LINEAGE_INPUT_INVALID' using errcode = '22023';
  end if;
  if not exists (select 1 from auth.users u where u.id = p_account_id) then
    raise exception 'ACCOUNT_LINEAGE_ACCOUNT_NOT_FOUND' using errcode = '42501';
  end if;

  -- One writer at a time per account, so a concurrent reclassification cannot
  -- interleave and leave the history disagreeing with the current row.
  perform pg_advisory_xact_lock(hashtextextended('uskoci:account-lineage:'||p_account_id::text, 150));

  select * into v_current from private.account_lineage_v5 where account_id = p_account_id for update;

  if not found then
    if p_expected_revision <> 0 then
      raise exception 'ACCOUNT_LINEAGE_REVISION_CONFLICT' using errcode = 'PT409';
    end if;
    v_next := 1;
    insert into private.account_lineage_v5(account_id, lineage, reason, source_ref, revision)
      values (p_account_id, p_lineage, btrim(p_reason), btrim(p_source_ref), v_next);
  else
    if v_current.revision <> p_expected_revision then
      raise exception 'ACCOUNT_LINEAGE_REVISION_CONFLICT' using errcode = 'PT409';
    end if;
    -- An identical restatement is a no-op rather than a new revision, so replaying
    -- the same admission never inflates the history.
    if v_current.lineage = p_lineage and v_current.reason = btrim(p_reason)
       and v_current.source_ref = btrim(p_source_ref) then
      return jsonb_build_object('accountId', p_account_id, 'lineage', v_current.lineage,
        'reason', v_current.reason, 'sourceRef', v_current.source_ref,
        'revision', v_current.revision, 'changed', false, 'authoritative', true);
    end if;
    v_next := v_current.revision + 1;
    update private.account_lineage_v5
       set lineage = p_lineage, reason = btrim(p_reason), source_ref = btrim(p_source_ref),
           revision = v_next, updated_at = clock_timestamp()
     where account_id = p_account_id;
  end if;

  insert into private.account_lineage_events_v5(account_id, from_lineage, to_lineage, reason, source_ref, revision)
    values (p_account_id, v_current.lineage, p_lineage, btrim(p_reason), btrim(p_source_ref), v_next);

  return jsonb_build_object('accountId', p_account_id, 'lineage', p_lineage,
    'reason', btrim(p_reason), 'sourceRef', btrim(p_source_ref),
    'revision', v_next, 'changed', true, 'authoritative', true);
end
$function$
