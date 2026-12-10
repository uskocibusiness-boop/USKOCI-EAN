CREATE OR REPLACE FUNCTION public.rpc_support_mark_read_v5(p_expected_user_id uuid, p_case_id uuid, p_sequence text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);g integer;c private.support_cases_v5;s bigint;begin
 if p_sequence is null or p_sequence!~'^[1-9][0-9]{0,15}$' then raise exception 'SUPPORT_CURSOR_INVALID' using errcode='22023';end if;
 perform pg_advisory_xact_lock_shared(private.support_operator_key_v5());
 if private.closure_auth_dispatched_v5(u) then raise exception 'ACCOUNT_CLOSING' using errcode='42501';end if;
 perform pg_advisory_xact_lock_shared(private.closure_account_key(u));g:=private.support_operator_revision_v5(u);s:=p_sequence::bigint;
 select * into c from private.support_cases_v5 where id=p_case_id;
 if not found or(c.account_id<>u and g is null) or not exists(select 1 from private.support_events_v5 where case_id=c.id and sequence=s) then raise exception 'SUPPORT_CASE_NOT_AVAILABLE' using errcode='42501';end if;
 perform private.support_auth_v5(u);
 insert into private.support_read_markers_v5(account_id,case_id,sequence) values(u,c.id,s)
 on conflict(account_id,case_id) do update set sequence=greatest(support_read_markers_v5.sequence,excluded.sequence),updated_at=clock_timestamp() returning sequence into s;
 if c.account_id<>u then insert into private.support_operator_audit_v5(actor_account_id,action,case_id,grant_revision) values(u,'MARK_READ',c.id,g);end if;
 return jsonb_build_object('accountId',u,'caseId',c.id,'sequence',s::text,'authoritative',true);
end $function$
