CREATE OR REPLACE FUNCTION public.rpc_get_reopen_remaining_search_receipt(p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  actor uuid := auth.uid(); request_id text:=btrim(coalesce(p_client_request_id,''));
  reason_text text:=left(btrim(coalesce(p_reason,'')),500); request_hash text;
  stored private.remaining_search_close_commands%rowtype;
begin
  if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null or p_expected_revision is null or p_expected_revision<1
     or p_expected_closed_at is null or not isfinite(p_expected_closed_at)
     or char_length(request_id) not between 8 and 193 then
    raise exception 'SEARCH_RECEIPT_INPUT_INVALID' using errcode='22023';
  end if;
  perform 1 from public.needs where id=p_need_id and requester_account_id=actor;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  request_hash:=encode(extensions.digest(convert_to(jsonb_build_object(
    'command','REOPEN_REMAINING_SEARCH_V1','needId',p_need_id,'expectedRevision',p_expected_revision,
    'reason',reason_text,'expectedClosedAtEpoch',extract(epoch from p_expected_closed_at)
  )::text,'UTF8'),'sha256'),'hex');
  select * into stored from private.remaining_search_close_commands
    where requester_account_id=actor and client_request_id='reopen:'||request_id;
  if not found then
    return jsonb_build_object('authoritative',true,'command','REOPEN_REMAINING_SEARCH_V1',
      'needId',p_need_id,'state','NOT_CONFIRMED','receipt',null);
  end if;
  if stored.request_hash is distinct from request_hash or stored.need_id<>p_need_id
     or stored.result->>'command' is distinct from 'REOPEN_REMAINING_SEARCH_V1'
     or stored.result->'remainingSearchClosed' is distinct from 'false'::jsonb
     or stored.result->'authoritative' is distinct from 'true'::jsonb then
    raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='PT409';
  end if;
  return jsonb_build_object('authoritative',true,'command','REOPEN_REMAINING_SEARCH_V1',
    'needId',p_need_id,'state','CONFIRMED','receipt',stored.result||jsonb_build_object('idempotentReplay',true));
end
$function$
