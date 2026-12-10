CREATE OR REPLACE FUNCTION public.rpc_request_data_export(p_client_request_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  v_request_id text:=btrim(coalesce(p_client_request_id,''));
  existing public.data_export_requests%rowtype;
  open_request public.data_export_requests%rowtype;
  created public.data_export_requests%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if char_length(v_request_id)<16 or char_length(v_request_id)>96 or v_request_id !~ '^[A-Za-z0-9_-]+$' then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('uskoci:data-export:'||u::text,0));

  select * into existing from public.data_export_requests d
  where d.account_id=u and d.client_request_id=v_request_id;
  if found then
    return jsonb_build_object(
      'receiptId',existing.id,'clientRequestId',existing.client_request_id,
      'status',existing.status,'requestedAt',existing.requested_at,
      'idempotentReplay',true,'downloadAvailable',false,'serverFulfillmentRequired',true
    );
  end if;

  -- PKG-029d (deep read 6.2): without a delivery policy no export can ever be delivered; say so instead of
  -- accepting a request that nothing would fulfil.
  if private.data_export_policy_binding() is null then
    raise exception 'DATA_EXPORT_POLICY_NOT_READY' using errcode='55000';
  end if;

  select * into open_request from public.data_export_requests d
  where d.account_id=u and d.status in ('REQUESTED','PROCESSING')
  order by d.requested_at desc limit 1;
  if open_request.id is not null then
    raise exception 'DATA_EXPORT_REQUEST_ALREADY_OPEN' using errcode='55000';
  end if;

  insert into public.data_export_requests(account_id,client_request_id)
  values(u,v_request_id)
  returning * into created;

  perform private.audit_marketplace(u,'DATA_EXPORT_REQUESTED','SYSTEM',created.id,null,
    jsonb_build_object('kind',created.request_kind,'source',created.request_source));

  return jsonb_build_object(
    'receiptId',created.id,'clientRequestId',created.client_request_id,
    'status',created.status,'requestedAt',created.requested_at,
    'idempotentReplay',false,'downloadAvailable',false,'serverFulfillmentRequired',true
  );
end;
$function$
