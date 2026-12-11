-- MB-07 rollback, SOURCE_ONLY: refuse to discard any group photo data.
do $source_only$ begin raise exception 'GROUP_PHOTO_ROLLBACK_SOURCE_ONLY'; end $source_only$;
begin;
do $guard$ begin
 if exists(select 1 from private.group_photo_uploads_v5) then
  raise exception 'GROUP_PHOTO_ROLLBACK_HAS_DATA';
 end if;
end $guard$;
drop function public.rpc_group_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid);
drop function public.rpc_group_photo_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb);
drop function public.rpc_send_group_photo_message_v5(uuid,uuid,uuid,text,uuid);
drop function private.group_message_write_v5(uuid,uuid,uuid,text,uuid);
drop function private.group_photo_document_v5(private.group_photo_uploads_v5);
alter table private.group_messages_v5 drop constraint group_messages_v5_content_check;
alter table private.group_messages_v5 add constraint group_messages_v5_body_check
 check(char_length(body) between 1 and 2000 and body=btrim(body));
alter table private.group_messages_v5 drop column photo_asset_id;
drop table private.group_photo_uploads_v5;
CREATE OR REPLACE FUNCTION public.rpc_send_group_message_v5(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid, p_body text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();g private.group_conversations_v5;m private.group_messages_v5;body text:=btrim(p_body);r uuid;seq bigint;a uuid;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_group_id is null or p_client_request_id is null or body is null or char_length(body) not between 1 and 2000 then raise exception 'GROUP_MESSAGE_INVALID' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-message:'||u::text||':'||p_client_request_id::text,137));
 select * into g from private.group_conversations_v5 where id=p_group_id for update;
 if not found or not private.group_member_v5(g,u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select * into m from private.group_messages_v5 where sender_account_id=u and client_request_id=p_client_request_id;
 if found then
  if m.group_id<>g.id or m.body<>body then raise exception 'GROUP_MESSAGE_KEY_REUSED' using errcode='22023';end if;
  return private.group_message_receipt_v5(m,true);
 end if;
 perform private.closure_assert_open(u,g.requester_account_id);
 if u<>g.requester_account_id then perform pg_advisory_xact_lock_shared(private.safety_pair_key(u,g.requester_account_id));end if;
 if not private.group_can_send_v5(g,u) then raise exception 'GROUP_READ_ONLY' using errcode='42501';end if;
 -- Safety and closure exclusive barriers never take group/domain row locks.
 -- All eligibility is read again under these shared barriers before admission.
 for r in select distinct account_id from private.group_memberships_v5 where group_id=g.id and ended_sequence is null
  union select g.requester_account_id order by 1 loop
  perform pg_advisory_xact_lock_shared(private.closure_account_key(r));
  if r<>u then perform pg_advisory_xact_lock_shared(private.safety_pair_key(u,r));end if;
 end loop;
 if not private.group_can_send_v5(g,u) then raise exception 'GROUP_READ_ONLY' using errcode='42501';end if;
 update private.group_conversations_v5 set sequence=sequence+1 where id=g.id returning sequence into seq;
 insert into private.group_messages_v5(group_id,sequence,sender_account_id,client_request_id,body,body_sha256)
 values(g.id,seq,u,p_client_request_id,body,encode(extensions.digest(convert_to(body,'UTF8'),'sha256'),'hex')) returning * into m;
 insert into private.group_message_visibility_v5(message_id,account_id,read_at)
 select m.id,x.account_id,case when x.account_id=u then m.created_at end from (
  select g.requester_account_id account_id union select t.account_id from private.group_memberships_v5 t
  where t.group_id=g.id and t.ended_sequence is null and t.joined_sequence<=seq) x
 where not private.closure_account_restricted(x.account_id) and (x.account_id=u or not private.safety_pair_blocked(u,x.account_id));
 -- WI-38: a reread hint on each eligible member's Agreement (agreement_invalidations_v1; RLS re-checks party, status and
 -- closure per event, the row carries only agreement_id and revision). The Agreement row is never locked here (lifecycle
 -- order is Agreement then group) and a hint row is never waited for: one held by a private message already yields its
 -- own hint, one held by lifecycle cleanup belongs to an Agreement that is ending.
 for a in select t.agreement_id from private.group_memberships_v5 t join public.agreements ag on ag.id=t.agreement_id
  where t.group_id=g.id and t.ended_sequence is null and t.joined_sequence<=seq and ag.status in('CONFIRMED','SUPERSEDED')
   and not private.closure_account_restricted(ag.requester_account_id) and not private.closure_account_restricted(ag.worker_account_id)
   and (t.account_id=u or not private.safety_pair_blocked(u,t.account_id))
  order by 1 loop
  perform 1 from public.agreement_invalidations_v1 where agreement_id=a for update skip locked;
  if found then update public.agreement_invalidations_v1 set revision=revision+1 where agreement_id=a;
  elsif not exists(select 1 from public.agreement_invalidations_v1 where agreement_id=a) then
   insert into public.agreement_invalidations_v1(agreement_id,revision) values(a,1) on conflict(agreement_id) do nothing;
  end if;
 end loop;
 return private.group_message_receipt_v5(m,false);
end $function$
;
CREATE OR REPLACE FUNCTION public.rpc_read_group_messages_v5(p_expected_user_id uuid, p_group_id uuid, p_after_sequence text DEFAULT NULL::text, p_before_sequence text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();g private.group_conversations_v5;after_seq bigint;before_seq bigint;messages jsonb;first_seq bigint;last_seq bigint;next_before text;next_after text;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if (p_after_sequence is not null and p_before_sequence is not null)
 or (p_after_sequence is not null and p_after_sequence!~'^(0|[1-9][0-9]{0,15})$')
 or (p_before_sequence is not null and p_before_sequence!~'^[1-9][0-9]{0,15}$') then raise exception 'GROUP_CURSOR_INVALID' using errcode='22023';end if;
 after_seq:=p_after_sequence::bigint;before_seq:=p_before_sequence::bigint;
 select * into g from private.group_conversations_v5 where id=p_group_id;
 if not found or not private.group_member_v5(g,u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select coalesce(jsonb_agg(jsonb_build_object('messageId',x.id,'sequence',x.sequence::text,'senderAccountId',x.sender_account_id,
  'body',x.body,'createdAt',x.created_at,'mine',x.sender_account_id=u) order by x.sequence),'[]'::jsonb),min(x.sequence),max(x.sequence)
 into messages,first_seq,last_seq from (select m.* from private.group_messages_v5 m
 join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
 where m.group_id=g.id and (after_seq is null or m.sequence>after_seq) and (before_seq is null or m.sequence<before_seq)
 order by case when after_seq is null then -m.sequence else m.sequence end limit 50) x;
 if exists(select 1 from private.group_messages_v5 m join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
  where m.group_id=g.id and m.sequence<first_seq) then next_before:=first_seq::text;end if;
 if exists(select 1 from private.group_messages_v5 m join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
  where m.group_id=g.id and m.sequence>last_seq) then next_after:=last_seq::text;end if;
 return jsonb_build_object('accountId',u,'groupId',g.id,'messages',messages,'nextBeforeSequence',next_before,'nextAfterSequence',next_after,'authoritative',true);
end $function$
;
commit;
