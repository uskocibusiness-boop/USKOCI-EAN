CREATE OR REPLACE FUNCTION public.rpc_resolve_activity_application_v1(p_expected_user_id uuid, p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
 u uuid := private.support_auth_v5(p_expected_user_id);
 v_need uuid;
 v_response uuid;
 v_worker uuid;
 v_type text;
 unavailable jsonb := jsonb_build_object('schema','ACTIVITY_APPLICATION_TARGET_V1',
   'accountId',u,'kind','UNAVAILABLE','authoritative',true);
begin
 select n.id,r.id,r.worker_account_id,e.event_type
 into v_need,v_response,v_worker,v_type
 from public.user_activity_events e
 join public.marketplace_responses r on r.id=e.entity_id
 join public.needs n on n.id=r.need_id
 join public.marketplace_response_versions rv on rv.response_id=r.id and rv.version=e.entity_version
 join public.notification_deliveries d on d.event_id=e.id
   and d.recipient_user_id=u and d.recipient_role='REQUESTER'
   and d.channel='IN_APP' and d.dedupe_key=e.dedupe_key||':in_app'
 where e.id=p_event_id and e.recipient_user_id=u and e.recipient_role='REQUESTER'
   and e.event_type in ('RESPONSE_RECEIVED','RESPONSE_UPDATED')
   and e.entity_type='RESPONSE' and e.entity_version>0
   and e.entity_version=r.current_version
   and rv.need_revision=n.revision
   and ((e.event_type='RESPONSE_RECEIVED' and e.entity_version=1
      and e.dedupe_key='response-received:'||r.id::text||':1')
    or (e.event_type='RESPONSE_UPDATED' and e.entity_version>1
      and e.dedupe_key='response-updated:'||r.id::text||':'||e.entity_version::text))
   and e.payload->>'needId'=n.id::text
   and e.payload->>'responseId'=r.id::text
   and e.payload->>'responseVersion'=e.entity_version::text
   and n.requester_account_id=u and r.worker_account_id<>u
   and n.status in ('PUBLISHED','SELECTION')
   and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
   and r.submitted_against_need_revision=n.revision
   and d.state in ('CREATED','SENT','DELIVERED','READ') and d.suppression_reason is null
   and private.accounts_same_world(u,r.worker_account_id)
   and not private.safety_event_blocked(e)
   and exists (select 1 from private.need_candidate_states_v5(n.id,array[r.id]) c
     where c.response_id=r.id and c.candidate_state='SELECTABLE')
 limit 1;
 if not found then
   perform private.support_auth_v5(u);
   return unavailable;
 end if;
 begin
   perform private.closure_assert_open(u,v_worker);
 exception when sqlstate '42501' then
   perform private.support_auth_v5(u);
   return unavailable;
 end;
 perform private.support_auth_v5(u);
 return jsonb_build_object('schema','ACTIVITY_APPLICATION_TARGET_V1',
   'accountId',u,'kind','APPLICATION','eventId',p_event_id,'eventType',v_type,
   'needId',v_need,'responseId',v_response,'role','REQUESTER','authoritative',true);
end;
$function$
