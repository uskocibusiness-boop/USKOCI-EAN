CREATE OR REPLACE FUNCTION private.support_safety_case_v5(r private.safety_reports, p_historical boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.support_cases_v5;begin
 if not p_historical then perform private.support_safe_exit_v5(r.reporter_account_id);end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:support:safety:'||r.id::text,10143));
 select * into c from private.support_cases_v5 where safety_report_id=r.id;if found then return c.id;end if;
 insert into private.support_cases_v5(account_id,channel,topic,title,context,safety_report_id,ordinary,created_at,updated_at)
 values(r.reporter_account_id,'SAFETY','SAFETY_REPORT',r.reason,jsonb_build_object('kind','SAFETY_REPORT','id',r.id,'revision',null,
 'content',jsonb_build_object('category',r.category,'needId',r.need_id,'agreementId',r.agreement_id,'createdAt',r.created_at)),r.id,false,r.created_at,r.created_at) returning * into c;
 insert into private.support_events_v5(case_id,sequence,actor_account_id,author_role,kind,created_at) values(c.id,1,r.reporter_account_id,'AUTHOR','SAFETY_REPORT',r.created_at);
 return c.id;
end $function$
