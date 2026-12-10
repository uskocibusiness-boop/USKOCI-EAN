CREATE OR REPLACE FUNCTION private.safety_event_blocked(e user_activity_events)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.agreements; peer uuid; target uuid;
begin
 -- Safe terminal notification must not make an active Agreement inescapable.
 if e.event_type in('AGREEMENT_CANCELLED','NEED_CANCELLED','EXECUTION_STATE_CHANGED','COMPLETION_REQUIRED','RECOVERY_OPENED') then return false; end if;
 if e.entity_type='AGREEMENT' then
  select * into a from public.agreements where id=e.entity_id;
  peer:=case when e.recipient_user_id=a.requester_account_id then a.worker_account_id when e.recipient_user_id=a.worker_account_id then a.requester_account_id end;
 elsif e.entity_type='RESPONSE' then
  select case when e.recipient_user_id=r.worker_account_id then n.requester_account_id
   when e.recipient_user_id=n.requester_account_id then r.worker_account_id end into peer
   from public.marketplace_responses r join public.needs n on n.id=r.need_id where r.id=e.entity_id;
 elsif e.entity_type='NEED' then
  select requester_account_id into peer from public.needs where id=e.entity_id;
 elsif e.entity_type='CLARIFICATION' then
  select case when e.recipient_user_id=n.requester_account_id then qa.asker_account_id else n.requester_account_id end into peer
   from private.preselection_qa_questions qa join public.needs n on n.id=qa.need_id where qa.id=e.entity_id;
 end if;
 if peer is null or peer=e.recipient_user_id then return false; end if;
 perform pg_advisory_xact_lock_shared(private.safety_pair_key(e.recipient_user_id,peer));
 return private.safety_pair_blocked(e.recipient_user_id,peer);
end;
$function$
