-- WI-21 DEV preimage: public.rpc_report_problem(uuid,text) md5 1cbdeb2adc7fd021ef4f3c2b4700fe9d; ACL postgres, authenticated, service_role
CREATE OR REPLACE FUNCTION public.rpc_report_problem(p_agreement_id uuid, p_narrative text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid:=auth.uid();
  v_need_id uuid;
  n public.needs%rowtype;
  a public.agreements%rowtype;
  x public.agreement_execution%rowtype;
  narrative text:=nullif(btrim(p_narrative),'');
  first_report boolean;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if narrative is null then raise exception 'NARRATIVE_REQUIRED' using errcode='22023'; end if;
  if length(narrative)>4000 then raise exception 'NARRATIVE_TOO_LONG' using errcode='22023'; end if;

  select ag.need_id into v_need_id from public.agreements ag where ag.id=p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;

  select * into n from public.needs nd where nd.id=v_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;

  select * into a from public.agreements ag where ag.id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  if uid<>a.requester_account_id and uid<>a.worker_account_id then
    raise exception 'NOT_PARTY' using errcode='42501';
  end if;
  if a.status<>'CONFIRMED' then
    raise exception 'AGREEMENT_NOT_REPORTABLE' using errcode='P0001',detail=a.status;
  end if;

  select * into x from public.agreement_execution ex where ex.agreement_id=a.id for update;
  if not found then raise exception 'EXECUTION_NOT_FOUND' using errcode='P0002'; end if;
  if x.state not in ('CONFIRMED','AWAITING_REQUESTER') then
    raise exception 'EXECUTION_NOT_REPORTABLE' using errcode='P0001',detail=x.state;
  end if;

  first_report:=x.problem_opened_at is null;

  update public.agreement_execution ex
     set problem_opened_at=coalesce(ex.problem_opened_at,statement_timestamp()),
         problem_narrative=coalesce(ex.problem_narrative,narrative),
         problem_opened_by=coalesce(ex.problem_opened_by,uid),
         updated_at=statement_timestamp()
   where ex.agreement_id=a.id
  returning ex.* into x;

  if first_report then
    if not private.safety_pair_blocked(a.requester_account_id,a.worker_account_id)
     and not private.closure_account_restricted(a.requester_account_id) and not private.closure_account_restricted(a.worker_account_id) then
    insert into public.agreement_messages(agreement_id,agreement_version,sender_account_id,body)
    values (a.id,a.current_version,uid,'⚠️ Prijavljen problem: '||narrative);
    end if;

    perform private.emit_event(
      case when uid=a.requester_account_id then a.worker_account_id else a.requester_account_id end,
      case when uid=a.requester_account_id then 'WORKER' else 'REQUESTER' end,
      'RECOVERY_OPENED',
      'AGREEMENT',a.id,a.current_version,
      'Prijavljen je problem',
      'Otvorite Dogovor da vidite prijavljeni problem.',
      'problem:'||a.id::text||':'||a.current_version::text,
      'NORMAL',
      jsonb_build_object('reportedByRole',
        case when uid=a.requester_account_id then 'REQUESTER' else 'WORKER' end),
      null
    );
  end if;

  return jsonb_build_object(
    'agreementId',a.id,
    'problemOpenedAt',x.problem_opened_at,
    'problemOpenedBy',x.problem_opened_by,
    'idempotentReplay',not first_report,
    'noAutomaticFaultOrDebt',true,
    'authoritative',true
  );
end;
$function$
