CREATE OR REPLACE FUNCTION public.rpc_get_data_export_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  r public.data_export_requests%rowtype;
  descriptor jsonb;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select * into r
  from public.data_export_requests d
  where d.account_id=u
  order by d.requested_at desc, d.id desc
  limit 1;

  if r.id is null then
    return jsonb_build_object(
      'hasRequest',false,'request',null,'fulfillment',null,
      'downloadAvailable',false,'serverFulfillmentRequired',true,'externalDsrChannelReady',false
    );
  end if;

  descriptor:=private.data_export_descriptor(r.id,u);
  return jsonb_build_object(
    'hasRequest',true,
    'request',jsonb_build_object(
      'receiptId',r.id,'clientRequestId',r.client_request_id,
      'kind',r.request_kind,'source',r.request_source,'status',r.status,
      'requestedAt',r.requested_at,'updatedAt',r.updated_at,
      'cancelledAt',r.cancelled_at,'completedAt',r.completed_at,
      'failureCode',r.failure_code
    ),
    'fulfillment',descriptor,'downloadAvailable',descriptor is not null,'serverFulfillmentRequired',true,'externalDsrChannelReady',false
  );
end;
$function$
