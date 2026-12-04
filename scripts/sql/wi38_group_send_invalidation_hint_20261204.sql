-- STATUS: APPLIED on DEV 2026-12-04 (ledger 424→425, post md5 06713a81adad22877f46de7de071ecc3; rolled-back proof: 2 eligible Agreements, each hint +1)
-- Expected post md5 06713a81adad22877f46de7de071ecc3
-- WI-38 / F-083: group messages produce the existing Agreement reread hint (Realtime on agreement_invalidations_v1), so the
-- group screen can drop its 8 s poll to a 60 s recovery read. Only rpc_send_group_message_v5 changes (not R10-sealed);
-- no table, trigger, policy or grant changes. Old clients keep polling and at most reread their private chat once per hint.
DO $preflight$ BEGIN
  IF md5(pg_get_functiondef('public.rpc_send_group_message_v5(uuid,uuid,uuid,text)'::regprocedure)) <> '8c91547c0d0111f8e069383b1944a1fa'
     OR (select proacl::text from pg_proc where oid='public.rpc_send_group_message_v5(uuid,uuid,uuid,text)'::regprocedure) <> '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
     OR NOT EXISTS (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='agreement_invalidations_v1')
  THEN RAISE EXCEPTION 'WI38_GROUP_SEND_PREIMAGE_DRIFT'; END IF;
END $preflight$;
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
DO $postflight$ BEGIN
  IF md5(pg_get_functiondef('public.rpc_send_group_message_v5(uuid,uuid,uuid,text)'::regprocedure)) <> '06713a81adad22877f46de7de071ecc3'
     OR (select proacl::text from pg_proc where oid='public.rpc_send_group_message_v5(uuid,uuid,uuid,text)'::regprocedure) <> '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  THEN RAISE EXCEPTION 'WI38_GROUP_SEND_POSTFLIGHT'; END IF;
END $postflight$;
