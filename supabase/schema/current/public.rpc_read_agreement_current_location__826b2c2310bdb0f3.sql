CREATE OR REPLACE FUNCTION public.rpc_read_agreement_current_location(p_expected_user_id uuid, p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); a public.agreements; e public.agreement_execution; can_use boolean; point jsonb; requested timestamptz;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_expected_user_id is distinct from u then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='42501'; end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id);
 if not found then raise exception 'AGREEMENT_NOT_AVAILABLE' using errcode='42501'; end if;
 select * into e from public.agreement_execution where agreement_id=a.id;
 can_use:=coalesce(a.status='CONFIRMED' and e.agreement_version=a.current_version and e.state in('CONFIRMED','AWAITING_REQUESTER')
   and e.mode in('PHYSICAL','PICKUP_DELIVERY') and private.safety_grant_valid(a.requester_account_id,a.worker_account_id,clock_timestamp()),false);
 if can_use then
  select c.created_at into requested from private.agreement_location_commands c
   where c.agreement_id=a.id and c.agreement_version=a.current_version and c.kind='REQUEST' and c.state='COMMITTED'
   and private.safety_grant_valid(a.requester_account_id,a.worker_account_id,c.created_at) order by c.created_at desc,c.client_request_id desc limit 1;
  select jsonb_build_object('latitude',p.latitude,'longitude',p.longitude,'accuracyMeters',p.accuracy_meters,
   'capturedAt',p.captured_at,'sharedAt',p.shared_at) into point
   from private.agreement_location_points p join private.agreement_location_commands c using(actor_account_id,client_request_id)
   where c.agreement_id=a.id and c.agreement_version=a.current_version and c.state='COMMITTED' and c.kind='SHARE'
   and c.actor_account_id=a.worker_account_id and private.safety_grant_valid(a.requester_account_id,a.worker_account_id,p.shared_at)
   order by p.shared_at desc,p.client_request_id desc limit 1;
 end if;
 return jsonb_build_object('agreementId',a.id,'agreementVersion',a.current_version,'role',case when u=a.worker_account_id then 'WORKER' else 'REQUESTER' end,
  'canShare',can_use and u=a.worker_account_id,'canRequest',can_use and u=a.requester_account_id,
  'requestedAt',requested,'point',point,'authoritative',true);
end; $function$
