CREATE OR REPLACE FUNCTION public.rpc_mark_response_viewed(p_response_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare actor uuid:=auth.uid(); need_id uuid; n public.needs; r public.marketplace_responses;
begin
 if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select x.need_id into need_id from public.marketplace_responses x where x.id=p_response_id;
 if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode='P0002'; end if;
 -- Need then Response: compatible with submit/selection/revision/cancellation.
 select * into n from public.needs where id=need_id for share;
 if not found or n.requester_account_id<>actor then raise exception 'NOT_REQUESTER' using errcode='42501'; end if;
 select * into r from public.marketplace_responses where id=p_response_id for update;
 if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode='P0002'; end if;
 if r.status='DRAFT' then raise exception 'RESPONSE_NOT_SUBMITTED' using errcode='P0001'; end if;
 if r.viewed_at is not null or r.status not in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED') then return; end if;
 update public.marketplace_responses set status=case when status in('SUBMITTED','DELIVERED') then 'VIEWED' else status end,
  viewed_at=statement_timestamp() where id=r.id;
 perform private.emit_event(r.worker_account_id,'WORKER','RESPONSE_VIEWED','RESPONSE',r.id,r.current_version,
  'Prijava je pregledana','Naručilac je pregledao Vašu prijavu.',
  'response-viewed:'||r.id::text,'NORMAL',jsonb_build_object('needId',r.need_id,'responseId',r.id),null);
end;
$function$
