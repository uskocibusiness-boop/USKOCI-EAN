CREATE OR REPLACE FUNCTION public.rpc_agreement_cancellation_v1(p_agreement_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_items jsonb;
begin
  -- CANCEL-INFO (2026-10-07): "Otkazano {datum} - {ko} - {razlog}" for the Dogovori list and detail, for the CALLER's own
  -- Dogovori only. The reason is the canceller's own message in the Dogovor's conversation, which both parties already read there
  -- (the chat readers show it whatever a later block says), so this discloses nothing beyond the Dogovor. An id that is not the
  -- caller's Dogovor, or does not exist, is simply left out (no error that would reveal it). Up to 100 ids per call, in the order
  -- given, each once.
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if private.closure_account_restricted(v_uid) then raise exception 'ACCOUNT_CLOSING' using errcode = '42501'; end if;
  if p_agreement_ids is null or cardinality(p_agreement_ids) not between 1 and 100 or array_ndims(p_agreement_ids) <> 1
     or array_position(p_agreement_ids, null) is not null then
    raise exception 'INVALID_AGREEMENT_IDS' using errcode = '22023';
  end if;
  select coalesce(jsonb_agg(x.item order by x.ord), '[]'::jsonb) into v_items
  from (
    select ids.ord, jsonb_build_object(
        'agreementId', a.id,
        'cancelled', a.status = 'CANCELLED',
        'cancelledAt', f.facts->'cancelledAt',
        'cancelledBy', f.facts->'cancelledBy',
        'cancelledByMe', case when f.facts->>'cancelledByAccountId' is null then null
                              else (f.facts->>'cancelledByAccountId')::uuid = v_uid end,
        'reason', f.facts->'reason',
        'reasonState', f.facts->'reasonState') as item
      from (select u.id, min(u.ord) as ord from unnest(p_agreement_ids) with ordinality u(id, ord) group by u.id) ids
      join public.agreements a on a.id = ids.id and v_uid in (a.requester_account_id, a.worker_account_id)
      left join lateral (select private.agreement_cancellation_facts_v1(a.id) as facts) f on a.status = 'CANCELLED'
  ) x;
  return jsonb_build_object('schema', 'AGREEMENT_CANCELLATION_V1', 'items', v_items, 'asOf', statement_timestamp(), 'authoritative', true);
end;
$function$
