CREATE OR REPLACE FUNCTION public.rpc_withdraw_agreement_change(p_proposal_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare actor uuid:=auth.uid(); aid uuid; a public.agreements; p public.agreement_change_proposals;
begin
 if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select agreement_id into aid from public.agreement_change_proposals where id=p_proposal_id and proposed_by_account_id=actor;
 if not found then raise exception 'CHANGE_PROPOSAL_NOT_FOUND' using errcode='P0002'; end if;
 perform 1 from public.needs where id=(select need_id from public.agreements where id=aid) for update;
 select * into a from public.agreements where id=aid for update;
 if not found or actor not in(a.requester_account_id,a.worker_account_id) then raise exception 'NOT_PARTY' using errcode='42501'; end if;
 select * into p from public.agreement_change_proposals where id=p_proposal_id for update;
 if p.proposed_by_account_id<>actor then raise exception 'NOT_PROPOSER' using errcode='42501'; end if;
 if p.status='WITHDRAWN' then return jsonb_build_object('proposalId',p.id,'status','WITHDRAWN','idempotentReplay',true,'authoritative',true); end if;
 if p.status<>'PENDING' then raise exception 'PROPOSAL_NOT_PENDING' using errcode='P0001'; end if;
 if a.status<>'CONFIRMED' or not exists(select 1 from public.agreement_execution x where x.agreement_id=a.id
   and x.agreement_version=a.current_version and x.state='CONFIRMED' and x.worker_marked_done_at is null) then
   raise exception 'AGREEMENT_CHANGE_AFTER_WORK_DONE' using errcode='P0001'; end if;
 update public.agreement_change_proposals set status='WITHDRAWN',responded_by_account_id=actor,responded_at=statement_timestamp() where id=p.id;
 return jsonb_build_object('proposalId',p.id,'status','WITHDRAWN','idempotentReplay',false,'authoritative',true);
end;
$function$
