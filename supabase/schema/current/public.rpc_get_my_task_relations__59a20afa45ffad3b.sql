CREATE OR REPLACE FUNCTION public.rpc_get_my_task_relations(p_need_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_items jsonb;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_need_ids is null or cardinality(p_need_ids) < 1 or cardinality(p_need_ids) > 100
     or array_position(p_need_ids, null) is not null then
    raise exception 'INVALID_INPUT' using errcode = '22023';
  end if;

  select coalesce(jsonb_agg(x.item order by x.need_id), '[]'::jsonb) into v_items
  from (
    select n.id as need_id, jsonb_build_object(
        'needId', n.id, 'relation', 'OWNER',
        'applicationId', null, 'applicationState', null, 'agreementId', null) as item
      from public.needs n
     where n.id = any(p_need_ids)
       and n.requester_account_id = v_uid
    union all
    -- The newest application that was ever sent; a DRAFT was never sent and is nobody's relation.
    select mine.need_id, jsonb_build_object(
        'needId', mine.need_id, 'relation', 'APPLIED',
        'applicationId', mine.application_id,
        'applicationState', private.my_application_state(
          mine.raw_status, mine.submitted_revision, mine.current_revision, mine.need_status, mine.agreement_id is not null),
        'agreementId', mine.agreement_id) as item
      from (
        select distinct on (r.need_id)
          r.need_id, r.id as application_id, r.status as raw_status,
          r.submitted_against_need_revision as submitted_revision,
          n.revision as current_revision, n.status as need_status,
          (select a.id from public.agreements a
            where a.selected_response_id = r.id
            order by a.created_at desc, a.id desc limit 1) as agreement_id
        from public.marketplace_responses r
        join public.needs n on n.id = r.need_id
        where r.need_id = any(p_need_ids)
          and r.worker_account_id = v_uid
          and r.status <> 'DRAFT'
          and n.requester_account_id <> v_uid
        order by r.need_id, r.created_at desc, r.id desc
      ) mine
  ) x;

  return jsonb_build_object('items', v_items, 'asOf', statement_timestamp());
end
$function$
