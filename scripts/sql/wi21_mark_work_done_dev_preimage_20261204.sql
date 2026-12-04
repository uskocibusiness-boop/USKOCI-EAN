-- WI-21 DEV preimage: public.rpc_mark_work_done(uuid) md5 d5bf8e8b738f8b7ac28a053985e655be; ACL postgres, authenticated, service_role
CREATE OR REPLACE FUNCTION public.rpc_mark_work_done(p_agreement_id uuid)
 RETURNS timestamp with time zone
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
  deadline timestamptz;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;

  select ag.need_id into v_need_id from public.agreements ag where ag.id=p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;

  select * into n from public.needs nd where nd.id=v_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;

  select * into a from public.agreements ag where ag.id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  if a.need_id<>n.id then raise exception 'AGREEMENT_NEED_MISMATCH' using errcode='P0001'; end if;
  if a.worker_account_id<>uid then raise exception 'ONLY_WORKER_CAN_MARK_DONE' using errcode='42501'; end if;

  select * into x from public.agreement_execution ex where ex.agreement_id=a.id for update;
  if not found then raise exception 'EXECUTION_NOT_FOUND' using errcode='P0002'; end if;
  if x.agreement_version<>a.current_version then
    raise exception 'EXECUTION_VERSION_MISMATCH' using errcode='P0001';
  end if;

  if a.status='CANCELLED' or x.state='CANCELLED' then
    raise exception 'AGREEMENT_CANCELLED' using errcode='P0001';
  end if;
  if a.status='COMPLETED' or x.state='COMPLETED' then
    raise exception 'AGREEMENT_ALREADY_COMPLETED' using errcode='P0001';
  end if;
  if a.status<>'CONFIRMED' then
    raise exception 'AGREEMENT_NOT_ACTIVE' using errcode='P0001',detail=a.status;
  end if;

  if x.state='AWAITING_REQUESTER' then
    if x.requester_deadline_at is null or x.worker_marked_done_at is null then
      raise exception 'COMPLETION_STATE_CORRUPT' using errcode='P0001';
    end if;
    return x.requester_deadline_at; -- exact replay, no UPDATE, no new event
  end if;

  if x.state<>'CONFIRMED' then
    raise exception 'EXECUTION_NOT_MARKABLE_DONE' using errcode='P0001',detail=x.state;
  end if;

  if exists(select 1 from public.agreement_change_proposals where agreement_id=a.id and status='PENDING') then
    raise exception 'AGREEMENT_CHANGE_PENDING' using errcode='P0001';
  end if;

  deadline:=statement_timestamp()+interval '48 hours';

  update public.agreement_execution ex
     set state='AWAITING_REQUESTER',
         worker_marked_done_at=statement_timestamp(),
         requester_deadline_at=deadline,
         updated_at=statement_timestamp()
   where ex.agreement_id=a.id
     and ex.state='CONFIRMED'
  returning ex.* into x;

  if not found then
    raise exception 'COMPLETION_TRANSITION_RACE' using errcode='P0001';
  end if;

  perform private.emit_event(
    a.requester_account_id,'REQUESTER','COMPLETION_REQUIRED',
    'AGREEMENT',a.id,a.current_version,
    'Završetak čeka Vašu potvrdu',
    'Uskočer je označio Dogovor kao završen.',
    'completion-required:'||a.id::text||':'||a.current_version::text,
    'NORMAL',
    jsonb_build_object('requesterDeadlineAt',deadline),
    deadline
  );

  return deadline;
end;
$function$
