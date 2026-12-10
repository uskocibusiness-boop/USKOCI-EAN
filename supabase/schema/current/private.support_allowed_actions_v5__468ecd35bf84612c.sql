CREATE OR REPLACE FUNCTION private.support_allowed_actions_v5(c private.support_cases_v5, u uuid, g integer)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select case when private.closure_auth_dispatched_v5(u) or private.closure_auth_dispatched_v5(c.account_id) or exists(select 1 from private.closure_executions_v5 where account_id in(u,c.account_id) and binding->>'adapterVersion' is distinct from 'OWNER_AF_D22_EVENT_ERASURE_V1') then '{}'::text[]
 when c.account_id=u then
 (case when c.status<>'CLOSED' then array['AUTHOR_REPLY'] else '{}'::text[] end)||
 (case when exists(select 1 from private.support_decisions_v5 d where d.case_id=c.id and not exists(select 1 from private.support_appeals_v5 a where a.decision_id=d.id and a.status<>'DECIDED')) then array['APPEAL'] else '{}'::text[] end)
 when g is null then '{}'::text[]
 when exists(select 1 from private.support_appeals_v5 a where a.case_id=c.id and a.status='RECEIVED') then array['CLAIM_APPEAL']
 when c.status='RECEIVED' then array['CLAIM']
 when exists(select 1 from private.support_appeals_v5 a where a.case_id=c.id and a.status='IN_REVIEW') then array['OPERATOR_REPLY','REQUEST_INFO','DECIDE_APPEAL']
 when c.status in('IN_REVIEW','WAITING_FOR_AUTHOR') then array['OPERATOR_REPLY','REQUEST_INFO','DECIDE']
 when c.status='DECIDED' then array['CLOSE'] else '{}'::text[] end
$function$
