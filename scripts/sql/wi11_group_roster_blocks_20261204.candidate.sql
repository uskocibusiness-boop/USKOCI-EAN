-- APPLIED TO DEV leqcwgzvjsxugfgzdmth 2026-12-04 as migration 20261204114543 (post md5 d999dc8bda40ec9e5b5a2a5958f68264). NOT PROD.
-- Rolled-back DEV proof on the real group: members 3 -> 2 with an active block (blocked hidden, self listed) -> 3 after lifting; readback 0 blocks.
-- WI-11 / F-307: the group roster (rpc_read_group_context_v5.members) leaves out a person blocked in either direction.
-- Response shape unchanged (old clients decode it as before); only the members array can be shorter. Messages, management
-- and admission are untouched. Uses the existing helper private.safety_pair_blocked (active blocks only).
-- Preimage: scripts/sql/wi11_dev_preimage_20261204.sql (md5 63d83fc150b35536b3a5f343249b8c8c). NOT PROD.
DO $wi11_preflight$
BEGIN
  IF md5(pg_get_functiondef('public.rpc_read_group_context_v5(uuid,uuid,uuid)'::regprocedure))<>'63d83fc150b35536b3a5f343249b8c8c'
  THEN RAISE EXCEPTION 'WI11_PREIMAGE_DRIFT'; END IF;
  IF to_regprocedure('private.safety_pair_blocked(uuid,uuid)') IS NULL THEN RAISE EXCEPTION 'WI11_HELPER_MISSING'; END IF;
END $wi11_preflight$;
CREATE OR REPLACE FUNCTION public.rpc_read_group_context_v5(p_expected_user_id uuid, p_agreement_id uuid, p_management_after_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();a public.agreements;g private.group_conversations_v5;n public.needs;members jsonb;management jsonb;unread integer;active_member boolean;management_next uuid;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id);
 if not found or private.closure_account_restricted(u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select * into g from private.group_conversations_v5 where need_id=a.need_id;
 if not found then return jsonb_build_object('accountId',u,'agreementId',a.id,'needId',a.need_id,'available',false,'group',null,'authoritative',true);end if;
 if not private.group_member_v5(g,u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select * into n from public.needs where id=g.need_id;
 active_member:=g.requester_account_id=u or exists(select 1 from private.group_memberships_v5 where group_id=g.id and account_id=u and ended_sequence is null);
 -- Former members do not learn later admissions or management changes.
 if active_member then
  select coalesce(jsonb_agg(jsonb_build_object('accountId',x.account_id,'profileId',x.profile_id,'displayName',coalesce(nullif(p.display_name,''),'Učesnik'),
   'role',x.role) order by x.role,x.account_id),'[]'::jsonb) into members
  from (select g.requester_account_id account_id,n.requester_profile_id profile_id,'REQUESTER'::text role
   union select m.account_id,m.profile_id,'PARTICIPANT' from private.group_memberships_v5 m where m.group_id=g.id and m.ended_sequence is null) x
   join public.app_profiles p on p.id=x.profile_id where not private.closure_account_restricted(x.account_id)
    -- WI-11 / F-307: a person blocked in either direction is not listed to the reader; the reader always sees self.
    and (x.account_id=u or not private.safety_pair_blocked(u,x.account_id));
 else members:='[]'::jsonb;end if;
 if u=g.requester_account_id then
  select coalesce(jsonb_agg(jsonb_build_object('agreementId',x.id,'accountId',x.worker_account_id,'status',x.status,'executionState',e.state,
   'problemOpened',e.problem_opened_at is not null) order by x.id),'[]'::jsonb) into management
  from (select * from public.agreements where need_id=g.need_id and (p_management_after_id is null or id>p_management_after_id) order by id limit 50) x
   left join public.agreement_execution e on e.agreement_id=x.id;
  select x.id into management_next from public.agreements x where x.need_id=g.need_id and (p_management_after_id is null or x.id>p_management_after_id)
   order by x.id offset 49 limit 1;
  if not exists(select 1 from public.agreements where need_id=g.need_id and id>management_next) then management_next:=null;end if;
 end if;
 select count(*)::integer into unread from private.group_messages_v5 m join private.group_message_visibility_v5 v on v.message_id=m.id
  where m.group_id=g.id and v.account_id=u and v.read_at is null;
 return jsonb_build_object('accountId',u,'agreementId',a.id,'needId',a.need_id,'available',true,'authoritative',true,
 'group',jsonb_build_object('groupId',g.id,'title',n.title,'canSend',private.group_can_send_v5(g,u),
 'terminal',n.status in('COMPLETED','CANCELLED','EXPIRED','ARCHIVED'),'role',case when u=g.requester_account_id then 'REQUESTER' else 'PARTICIPANT' end,
 'members',members,'management',management,'managementNextId',management_next,'unreadCount',unread));
end $function$;
REVOKE ALL ON FUNCTION public.rpc_read_group_context_v5(uuid,uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_read_group_context_v5(uuid,uuid,uuid) TO authenticated, service_role;
