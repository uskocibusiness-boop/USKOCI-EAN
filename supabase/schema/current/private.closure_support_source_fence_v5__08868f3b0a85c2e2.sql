CREATE OR REPLACE FUNCTION private.closure_support_source_fence_v5(a uuid, k text, i uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare own uuid;peer uuid;n public.needs;m public.agreement_messages;gm private.group_messages_v5;g public.agreements;begin
 perform pg_advisory_xact_lock(private.support_operator_key_v5());
 -- Authenticate visibility before resolving another owner's barrier. The
 -- original reference routine repeats its visibility/revision checks afterward.
 if k='TASK' then
  select * into n from public.needs where id=i;
  if not found or not(n.requester_account_id=a or n.status in('PUBLISHED','SELECTION') or rls_private.need_participant_can_read(n.id)) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  own:=n.requester_account_id;
 elsif k='AGREEMENT' then
  select * into g from public.agreements where id=i;
  if not found or a not in(g.requester_account_id,g.worker_account_id) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  own:=g.requester_account_id;peer:=g.worker_account_id;
 elsif k='AGREEMENT_MESSAGE' then
  select * into m from public.agreement_messages where id=i;select * into g from public.agreements where id=m.agreement_id;
  if g.id is null or a not in(g.requester_account_id,g.worker_account_id) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;own:=m.sender_account_id;
 elsif k='GROUP_MESSAGE' then
  select * into gm from private.group_messages_v5 where id=i;
  if not found or not exists(select 1 from private.group_message_visibility_v5 where message_id=i and account_id=a)
  or not exists(select 1 from private.group_conversations_v5 gr where gr.id=gm.group_id and private.group_member_v5(gr,a)) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;own:=gm.sender_account_id;
 elsif k='TASK_REVIEW' then
  if not exists(select 1 from private.ai_task_reviews where id=i and account_id=a) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;own:=a;
 elsif k<>'SAFETY_REPORT' then raise exception 'SUPPORT_REFERENCE_INVALID' using errcode='22023';end if;
 -- A source already closing cannot be copied anew. Existing stored snapshots,
 -- their owned reads and freeform rights submissions do not call this fence.
 if own is not null then perform private.closure_assert_open(own,peer);end if;
end $function$
