CREATE OR REPLACE FUNCTION public.rpc_cancel_data_export(p_receipt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  r public.data_export_requests%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_receipt_id is null then raise exception 'INVALID_RECEIPT_ID' using errcode='22023'; end if;

  perform pg_advisory_xact_lock(hashtextextended('uskoci:data-export:'||u::text,0));

  select * into r from public.data_export_requests d
  where d.id=p_receipt_id and d.account_id=u
  for update;
  if not found then raise exception 'DATA_EXPORT_REQUEST_NOT_FOUND' using errcode='P0002'; end if;

  if r.status='CANCELLED' then
    return jsonb_build_object('receiptId',r.id,'status',r.status,'cancelledAt',r.cancelled_at,'idempotentReplay',true);
  end if;
  if r.status<>'REQUESTED' then
    raise exception 'DATA_EXPORT_REQUEST_NOT_CANCELLABLE' using errcode='55000';
  end if;

  update public.data_export_requests
  set status='CANCELLED',cancelled_at=statement_timestamp(),updated_at=statement_timestamp()
  where id=r.id
  returning * into r;

  perform private.audit_marketplace(u,'DATA_EXPORT_CANCELLED','SYSTEM',r.id,null,'{}'::jsonb);

  return jsonb_build_object('receiptId',r.id,'status',r.status,'cancelledAt',r.cancelled_at,'idempotentReplay',false);
end;
$function$
