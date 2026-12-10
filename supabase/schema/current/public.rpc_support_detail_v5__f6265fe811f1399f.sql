CREATE OR REPLACE FUNCTION public.rpc_support_detail_v5(p_expected_user_id uuid, p_case_id uuid, p_after_sequence text DEFAULT '0'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);g integer:=private.support_operator_revision_v5(u);c private.support_cases_v5;
 evs jsonb;ds jsonb;aps jsonb;es jsonb;ids uuid[];after_seq bigint;last_seq bigint;next_seq text;begin
 if p_after_sequence is null or p_after_sequence!~'^(0|[1-9][0-9]{0,15})$' then raise exception 'SUPPORT_CURSOR_INVALID' using errcode='22023';end if;
 after_seq:=p_after_sequence::bigint;
 select * into c from private.support_cases_v5 where id=p_case_id;
 if not found or(c.account_id<>u and g is null) then raise exception 'SUPPORT_CASE_NOT_AVAILABLE' using errcode='42501';end if;
 select coalesce(jsonb_agg(private.support_event_document_v5(e) order by e.sequence),'[]'),array_agg(e.id),max(e.sequence)
 into evs,ids,last_seq from(select * from private.support_events_v5 where case_id=c.id and sequence>after_seq order by sequence limit 50)e;
 if exists(select 1 from private.support_events_v5 where case_id=c.id and sequence>last_seq) then next_seq:=last_seq::text;end if;
 select coalesce(jsonb_agg(private.support_decision_document_v5(d) order by d.created_at,d.id),'[]') into ds from private.support_decisions_v5 d
 where d.case_id=c.id and exists(select 1 from private.support_events_v5 e where e.id=any(ids) and e.decision_id=d.id);
 select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'caseId',a.case_id,'decisionId',a.decision_id,'status',a.status,'decisionResultId',a.decision_result_id,'createdAt',a.created_at) order by a.created_at,a.id),'[]') into aps from private.support_appeals_v5 a
 where a.case_id=c.id and exists(select 1 from private.support_events_v5 e where e.id=any(ids) and e.appeal_id=a.id);
 select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'eventId',e.event_id,'reference',e.snapshot,'createdAt',e.created_at) order by e.created_at,e.id),'[]') into es from private.support_evidence_v5 e where e.case_id=c.id and e.event_id=any(ids);
 if c.account_id<>u then insert into private.support_operator_audit_v5(actor_account_id,action,case_id,grant_revision) values(u,'DETAIL_READ',c.id,g);end if;
 perform private.support_auth_v5(u);
 return jsonb_build_object('accountId',u,'case',jsonb_build_object('id',c.id,'caseNumber',c.case_number::text,'authorAccountId',c.account_id,'channel',c.channel,'topic',c.topic,'title',c.title,
 'desiredOutcome',c.desired_outcome,'context',c.context,'status',c.status,'revision',c.revision,'lastSequence',c.sequence::text,'createdAt',c.created_at,'updatedAt',c.updated_at),
 'viewerRole',case when c.account_id=u then 'AUTHOR' else 'OPERATOR' end,'operatorAvailable',g is not null,'allowedActions',to_jsonb(private.support_allowed_actions_v5(c,u,g)),
 'events',evs,'decisions',ds,'appeals',aps,'evidence',es,'nextAfterSequence',next_seq,'authoritative',true);
end $function$
