CREATE OR REPLACE FUNCTION public.rpc_support_inbox_v5(p_expected_user_id uuid, p_mode text, p_before_case_number text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);g integer:=private.support_operator_revision_v5(u);items jsonb;last_number bigint;next_number text;before_number bigint;begin
 if p_mode is null or p_mode not in('OWN','OPERATOR','SAFETY') or (p_before_case_number is not null and p_before_case_number!~'^[1-9][0-9]{0,17}$') then raise exception 'SUPPORT_CURSOR_INVALID' using errcode='22023';end if;
 if p_mode<>'OWN' and g is null then raise exception 'SUPPORT_OPERATOR_REQUIRED' using errcode='42501';end if;
 before_number:=p_before_case_number::bigint;
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'caseNumber',c.case_number::text,'channel',c.channel,'topic',c.topic,'status',c.status,'revision',c.revision,
 'lastSequence',c.sequence::text,'createdAt',c.created_at,'updatedAt',c.updated_at,
 'context',case when c.context='{}' then null else jsonb_build_object('kind',c.context->'kind','id',c.context->'id','revision',c.context->'revision') end,
 'unread',exists(select 1 from private.support_events_v5 e where e.case_id=c.id and e.actor_account_id<>u and e.sequence>coalesce((select m.sequence from private.support_read_markers_v5 m where m.account_id=u and m.case_id=c.id),0))) order by c.case_number desc),'[]'),min(c.case_number)
 into items,last_number from (select * from private.support_cases_v5 x where (p_mode<>'OWN' or x.account_id=u) and(p_mode<>'SAFETY' or x.channel='SAFETY')
 and(before_number is null or x.case_number<before_number) order by x.case_number desc limit 50)c;
 if exists(select 1 from private.support_cases_v5 c where c.case_number<last_number and(p_mode<>'OWN' or c.account_id=u) and(p_mode<>'SAFETY' or c.channel='SAFETY')) then next_number:=last_number::text;end if;
 if p_mode<>'OWN' then insert into private.support_operator_audit_v5(actor_account_id,action,grant_revision) values(u,'INBOX_'||p_mode,g);end if;
 perform private.support_auth_v5(u);
 return jsonb_build_object('accountId',u,'mode',p_mode,'operatorAvailable',g is not null,'cases',items,'nextBeforeCaseNumber',next_number,'authoritative',true);
end $function$
