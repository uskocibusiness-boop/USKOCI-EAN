CREATE OR REPLACE FUNCTION private.qa_ai_assert_actor(a uuid, nid uuid, rev integer, qid uuid, t text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;q private.preselection_qa_questions;
begin
 -- Match publication's policy-before-parent lock order, including policy insert
 -- phantoms. Parent UPDATE fences new FK children; existing material rows lock.
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs in share mode;
 if t='ANSWER' then select * into q from private.preselection_qa_questions where id=qid and need_id=nid for update;
  if not found or q.need_revision<>rev or q.status in('IGNORED','REPORTED') then raise exception 'QUESTION_NOT_ANSWERABLE' using errcode='42501';end if;end if;
 select * into n from public.needs where id=nid for update;
 if not found or n.revision<>rev or n.status not in('PUBLISHED','ACTIVE') then raise exception 'STALE_NEED_REVISION' using errcode='42501';end if;
 perform 1 from public.need_geography where need_id=nid for share;
 perform 1 from public.need_sensitive where need_id=nid for share;
 perform 1 from public.need_requirement_details where need_id=nid for share;
 perform private.closure_assert_open(a,n.requester_account_id);
 if t='ASK' then
  perform 1 from public.app_profiles where account_id=a and kind='WORKER' and profile_status='ACTIVE' for share;
  if a=n.requester_account_id or not found then raise exception 'ACTIVE_WORKER_REQUIRED' using errcode='42501';end if;
  perform private.ru4b_assert_block_authority_ready(a,n.requester_account_id);
 else
  if a<>n.requester_account_id then raise exception 'NOT_NEED_OWNER' using errcode='42501';end if;
  perform private.ru4b_assert_block_authority_ready(q.asker_account_id,a);
 end if;
end $function$
