-- SOURCE-ONLY SQL package. Compose after match_score_retirement_20261210.candidate.sql,
-- whose single dispatch writer owns the final opportunity title directly.
-- Writers own their final Serbian copy; emit_event only owns durable event and delivery semantics.
-- CREATE OR REPLACE preserves existing EXECUTE grants and ownership for each existing function.
-- Promotion requires the final whole-schema R10 preimage, closure rebaseline and rollback.
DO $source_only$ BEGIN RAISE EXCEPTION 'NOTIFICATION_COPY_DIRECT_SOURCE_ONLY_R10_REBASELINE_REQUIRED'; END $source_only$;
BEGIN;

-- private.emit_event__d60a2ad62dd52265.sql
CREATE OR REPLACE FUNCTION private.emit_event(p_recipient uuid, p_role text, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer, p_title text, p_body text, p_dedupe_key text, p_urgency text DEFAULT 'NORMAL'::text, p_payload jsonb DEFAULT '{}'::jsonb, p_expires_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_event_id uuid;
  v_prefs public.notification_preferences%rowtype;
  v_cat text := private.category_of_event(p_event_type);
  v_cat_on boolean;
  v_prio text := 'NORMAL';
  v_suppress text;
begin
  p_urgency := 'NORMAL';
  -- 1) durable event, idempotentno
  insert into public.user_activity_events
    (recipient_user_id, recipient_role, event_type, entity_type, entity_id,
     entity_version, urgency, payload, dedupe_key)
  values (p_recipient, p_role, p_event_type, p_entity_type, p_entity_id,
     p_entity_version, p_urgency, p_payload, p_dedupe_key)
  on conflict (dedupe_key) do nothing
  returning id into v_event_id;

  if v_event_id is null then
    return null;  -- vec emitovano; nista se ne duplira
  end if;

  -- 2) preference; ako red ne postoji, za IN_APP vaze podrazumevane vrednosti. PUSH odlucuje jedan pomocnik (WI-34).
  select * into v_prefs from public.notification_preferences
   where user_id = p_recipient and role_context = p_role;
  if not found then
    v_prefs.in_app_enabled := true;
    v_prefs.quiet_hours_enabled := false;
      v_prefs.opportunities_enabled := true; v_prefs.responses_enabled := true;
    v_prefs.dogovor_enabled := true; v_prefs.execution_enabled := true;
    v_prefs.recovery_enabled := true; v_prefs.account_enabled := true;
  end if;

  v_cat_on := case v_cat
    when 'opportunities' then v_prefs.opportunities_enabled
    when 'responses'     then v_prefs.responses_enabled
    when 'dogovor'       then v_prefs.dogovor_enabled
    when 'execution'     then v_prefs.execution_enabled
    when 'recovery'      then v_prefs.recovery_enabled
    else v_prefs.account_enabled end;

  -- 3) IN_APP
  insert into public.notification_deliveries
    (event_id, recipient_user_id, recipient_role, channel, priority, state,
     suppression_reason, title, body, dedupe_key, expires_at)
  values (v_event_id, p_recipient, p_role, 'IN_APP', v_prio,
     case when v_prefs.in_app_enabled and v_cat_on then 'CREATED' else 'SUPPRESSED' end,
     case when v_prefs.in_app_enabled and v_cat_on then null
          when not v_cat_on then 'CATEGORY_OFF' else 'IN_APP_OFF' end,
     p_title, p_body, p_dedupe_key || ':in_app', p_expires_at)
  on conflict (dedupe_key) do nothing;

  -- 4) PUSH — ista odluka kao provera pre slanja i prikaz podesavanja (WI-34): bez reda nema push-a
  v_suppress := private.push_preference_suppression_v1(p_recipient, p_role, p_event_type, statement_timestamp());

  insert into public.notification_deliveries
    (event_id, recipient_user_id, recipient_role, channel, priority, state,
     suppression_reason, title, body, dedupe_key, expires_at)
  values (v_event_id, p_recipient, p_role, 'PUSH', v_prio,
     case when v_suppress is null then 'CREATED' else 'SUPPRESSED' end,
     v_suppress, p_title, p_body, p_dedupe_key || ':push', p_expires_at)
  on conflict (dedupe_key) do nothing;

  return v_event_id;
end;
$function$;

-- public.rpc_cancel_need__aa12a04d959788b8.sql
CREATE OR REPLACE FUNCTION public.rpc_cancel_need(p_need_id uuid, p_need_revision integer, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  n public.needs;
  affected_responses integer := 0;
  w record;
begin
  if u is null then raise exception using errcode='42501', message='AUTH_REQUIRED'; end if;

  -- Same lock as selection, dispatch and submission. Whichever transaction owns
  -- this row determines the canonical outcome of a race.
  select * into n from public.needs where id = p_need_id for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;
  if n.requester_account_id <> u then
    raise exception using errcode='42501', message='FORBIDDEN';
  end if;

  if n.status = 'CANCELLED' then
    return jsonb_build_object(
      'needId', n.id,
      'status', n.status,
      'revision', n.revision,
      'affectedResponses', 0,
      'idempotentReplay', true,
      'authoritative', true
    );
  end if;

  if n.revision is distinct from p_need_revision then
    raise exception using errcode='P0001', message='STALE_REVIEW_REQUIRED';
  end if;

  -- Once a seat is selected, cancellation belongs to the Agreement lifecycle.
  -- Historical CANCELLED Agreements do not keep the remaining Need hostage.
  if exists (
       select 1 from public.need_selections s
        where s.need_id = n.id and s.status = 'SELECTED'
     )
     or exists (
       select 1 from public.agreements a
        where a.need_id = n.id
          and a.status in ('CONFIRMED','SUPERSEDED','COMPLETED')
     )
     or exists (
       select 1 from public.marketplace_responses r
        where r.need_id = n.id and r.status = 'SELECTED'
     ) then
    raise exception using errcode='P0001',
      message='NEED_CANCELLATION_REQUIRES_AGREEMENT_FLOW';
  end if;

  if n.status not in ('DRAFT','PUBLISHED','SELECTION') then
    raise exception using errcode='22023', message='NEED_NOT_CANCELLABLE';
  end if;

  -- Stop every pending side effect before emitting the terminal event.
  update public.notification_deliveries d
     set state = 'EXPIRED'
    from public.user_activity_events e
   where d.event_id = e.id
     and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE')
     and (
       (e.entity_type = 'NEED' and e.entity_id = n.id)
       or (e.entity_type = 'RESPONSE' and exists (
         select 1 from public.marketplace_responses r
          where r.id = e.entity_id and r.need_id = n.id
       ))
       or (e.entity_type = 'AGREEMENT' and exists (
         select 1 from public.agreements a
          where a.id = e.entity_id and a.need_id = n.id
       ))
     );

  update public.dispatch_rounds
     set status = 'STOPPED', stop_reason = 'NEED_CANCELLED'
   where need_id = n.id and status in ('PLANNED','SENT');

  update public.opportunity_deliveries
     set status = 'EXPIRED'
   where need_id = n.id and status in ('READY','SEEN');

  delete from private.dispatch_schedule where need_id = n.id;

  update public.access_grants g
     set status = 'REVOKED',
         revoked_at = coalesce(g.revoked_at, statement_timestamp())
   where g.status = 'GRANTED'
     and exists (
       select 1 from public.agreements a
        where a.id = g.agreement_id and a.need_id = n.id
     );

  perform set_config('uskoci.need_lifecycle', 'CANCEL_NEED', true);
  update public.needs
     set status = 'CANCELLED', urgent = false
   where id = n.id;

  -- Versions are never deleted or rewritten. Only the live Response outcome
  -- changes, and each affected worker receives an independently deduped event.
  for w in
    update public.marketplace_responses r
       set status = 'EXPIRED', selected_at = null
     where r.need_id = n.id
       and r.status in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE')
     returning r.id, r.worker_account_id, r.current_version
  loop
    affected_responses := affected_responses + 1;
    perform private.emit_event(
      w.worker_account_id,
      'WORKER',
      'NEED_CANCELLED',
      'NEED',
      n.id,
      n.revision,
      'Zadatak je otkazan',
      'Zadatak za koji imate prijavu je otkazan.',
      'need-cancelled:' || n.id::text || ':' || n.revision::text || ':worker:' || w.worker_account_id::text,
      'NORMAL',
      jsonb_build_object(
        'reason', 'REQUESTER_CANCELLED',
        'reasonProvided', char_length(btrim(coalesce(p_reason, ''))) > 0
      ),
      null
    );
  end loop;

  perform private.audit_marketplace(
    u,
    'NEED_CANCELLED',
    'NEED',
    n.id,
    n.revision,
    jsonb_build_object('reason', left(btrim(coalesce(p_reason, '')), 500))
  );

  return jsonb_build_object(
    'needId', n.id,
    'status', 'CANCELLED',
    'revision', n.revision,
    'affectedResponses', affected_responses,
    'idempotentReplay', false,
    'authoritative', true
  );
end;
$function$;

-- public.rpc_confirm_completion__a3a3933cfe7140b2.sql
CREATE OR REPLACE FUNCTION public.rpc_confirm_completion(p_agreement_id uuid)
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
  v_completed_at timestamptz;
  need_completed boolean;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;

  select ag.need_id into v_need_id from public.agreements ag where ag.id=p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;

  select * into n from public.needs nd where nd.id=v_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;

  select * into a from public.agreements ag where ag.id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  if a.need_id<>n.id then raise exception 'AGREEMENT_NEED_MISMATCH' using errcode='P0001'; end if;
  if a.requester_account_id<>uid then
    raise exception 'ONLY_REQUESTER_CAN_CONFIRM_COMPLETION' using errcode='42501';
  end if;

  select * into x from public.agreement_execution ex where ex.agreement_id=a.id for update;
  if not found then raise exception 'EXECUTION_NOT_FOUND' using errcode='P0002'; end if;
  if x.agreement_version<>a.current_version then
    raise exception 'EXECUTION_VERSION_MISMATCH' using errcode='P0001';
  end if;

  if a.status='COMPLETED' and x.state='COMPLETED' then
    return jsonb_build_object(
      'agreementId',a.id,'state','COMPLETED',
      'completedAt',x.completed_at,
      'idempotentReplay',true,'authoritative',true
    );
  end if;

  if a.status='CANCELLED' or x.state='CANCELLED' then
    raise exception 'AGREEMENT_CANCELLED' using errcode='P0001';
  end if;

  if a.status<>'CONFIRMED'
     or x.state not in ('CONFIRMED','AWAITING_REQUESTER') then
    raise exception 'COMPLETION_NOT_CONFIRMABLE'
      using errcode='P0001',
            detail=jsonb_build_object('agreementStatus',a.status,'executionState',x.state)::text;
  end if;

  if exists(select 1 from public.agreement_change_proposals where agreement_id=a.id and status='PENDING') then
    raise exception 'AGREEMENT_CHANGE_PENDING' using errcode='P0001';
  end if;

  v_completed_at:=statement_timestamp();

  update public.agreement_execution ex
     set state='COMPLETED',
         completed_at=coalesce(ex.completed_at,v_completed_at),
         requester_deadline_at=null,
         updated_at=statement_timestamp()
   where ex.agreement_id=a.id
  returning ex.* into x;

  update public.agreements ag
     set status='COMPLETED',updated_at=statement_timestamp()
   where ag.id=a.id;

  need_completed:=private.sync_need_completion(n.id);

  perform private.emit_event(
    a.worker_account_id,'WORKER','EXECUTION_STATE_CHANGED',
    'AGREEMENT',a.id,a.current_version,
    'Dogovor je završen',
    'Završetak Dogovora je potvrđen.',
    'completed:worker:'||a.id::text||':'||a.current_version::text,
    'NORMAL',
    jsonb_build_object('completedAt',x.completed_at),
    null
  );

  return jsonb_build_object(
    'agreementId',a.id,
    'state','COMPLETED',
    'completedAt',x.completed_at,
    'needCompleted',need_completed,
    'problemWasPreviouslyReported',x.problem_opened_at is not null,
    'idempotentReplay',false,
    'authoritative',true
  );
end;
$function$;

-- public.rpc_mark_response_viewed__071aaaaf76f355dc.sql
CREATE OR REPLACE FUNCTION public.rpc_mark_response_viewed(p_response_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare actor uuid:=auth.uid(); need_id uuid; n public.needs; r public.marketplace_responses;
begin
 if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select x.need_id into need_id from public.marketplace_responses x where x.id=p_response_id;
 if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode='P0002'; end if;
 -- Need then Response: compatible with submit/selection/revision/cancellation.
 select * into n from public.needs where id=need_id for share;
 if not found or n.requester_account_id<>actor then raise exception 'NOT_REQUESTER' using errcode='42501'; end if;
 select * into r from public.marketplace_responses where id=p_response_id for update;
 if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode='P0002'; end if;
 if r.status='DRAFT' then raise exception 'RESPONSE_NOT_SUBMITTED' using errcode='P0001'; end if;
 if r.viewed_at is not null or r.status not in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED') then return; end if;
 update public.marketplace_responses set status=case when status in('SUBMITTED','DELIVERED') then 'VIEWED' else status end,
  viewed_at=statement_timestamp() where id=r.id;
 perform private.emit_event(r.worker_account_id,'WORKER','RESPONSE_VIEWED','RESPONSE',r.id,r.current_version,
  'Prijava je pregledana','Vaša prijava je pregledana.',
  'response-viewed:'||r.id::text,'NORMAL',jsonb_build_object('needId',r.need_id,'responseId',r.id),null);
end;
$function$;

-- public.rpc_mark_work_done__c36c3a0593abc476.sql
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
    'Dogovor je označen kao završen.',
    'completion-required:'||a.id::text||':'||a.current_version::text,
    'NORMAL',
    jsonb_build_object('requesterDeadlineAt',deadline),
    deadline
  );

  return deadline;
end;
$function$;

-- public.rpc_ru4b_answer_preselection_question__138223d4d440241c.sql
CREATE OR REPLACE FUNCTION public.rpc_ru4b_answer_preselection_question(p_question_id uuid, p_answer_text text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_q private.preselection_qa_questions%rowtype;
  v_need public.needs%rowtype;
  v_text text:=btrim(coalesce(p_answer_text,''));
  v_floor text;
  v_fp text;
  v_materiality text;
  v_semantic text;
  v_existing private.preselection_qa_commands%rowtype;
  v_version integer;
  v_result jsonb;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='P0001'; end if;
  if p_request_id is null then raise exception 'REQUEST_ID_REQUIRED' using errcode='P0001'; end if;
  if v_text='' then raise exception 'ANSWER_REQUIRED' using errcode='P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_uid::text || E'\n' || p_request_id::text,4413));
  v_semantic:=encode(extensions.digest(convert_to(jsonb_build_object(
    'command','RU4B_ANSWER','questionId',p_question_id,'answer',v_text
  )::text,'UTF8'),'sha256'),'hex');
  select * into v_existing from private.preselection_qa_commands where actor_account_id=v_uid and request_id=p_request_id;
  if found then
    if v_existing.command_type<>'ANSWER' or v_existing.semantic_hash<>v_semantic then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='P0001'; end if;
    return v_existing.result || jsonb_build_object('idempotentReplay',true);
  end if;
  select * into v_q from private.preselection_qa_questions where id=p_question_id for update;
  if not found then raise exception 'QUESTION_NOT_FOUND' using errcode='P0001'; end if;
  if v_q.status in ('IGNORED','REPORTED') then raise exception 'QUESTION_NOT_ANSWERABLE' using errcode='P0001'; end if;
  select * into v_need from public.needs where id=v_q.need_id for share;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0001'; end if;
  if v_need.requester_account_id<>v_uid then raise exception 'NOT_NEED_OWNER' using errcode='P0001'; end if;
  if v_need.revision<>v_q.need_revision then raise exception 'QUESTION_STALE_AFTER_NEED_REVISION' using errcode='P0001'; end if;
  if v_need.status not in ('PUBLISHED','SELECTION') then raise exception 'NEED_NOT_PUBLIC' using errcode='P0001'; end if;
  perform private.ru4b_assert_block_authority_ready(v_q.asker_account_id,v_uid);
  perform private.ru4b_assert_numeric_policy_v5(v_uid,'ANSWER',v_q.need_id,v_q.need_revision,v_q.id,v_text);
  v_floor:=private.ru4b_public_floor_reason(v_text);
  if v_floor is not null then raise exception '%',v_floor using errcode='P0001'; end if;
  v_fp:=private.ru4b_content_fingerprint('ANSWER',v_q.need_id,v_q.need_revision,v_q.id,v_text);
  v_materiality:=private.ru4b_exact_materiality(v_q.id,v_q.need_id,v_q.need_revision,v_fp);
  if v_materiality is null then raise exception 'RU4B_MATERIALITY_NOT_READY' using errcode='P0001'; end if;
  if v_materiality='MATERIAL' then raise exception 'RU4B_MATERIAL_REQUIRES_RU4_EDIT' using errcode='P0001'; end if;
  if not private.ru4b_has_exact_policy_allow('ANSWER',v_q.need_id,v_q.need_revision,v_q.id,v_fp) then
    raise exception 'PRESELECTION_QA_POLICY_NOT_READY' using errcode='P0001';
  end if;
  select coalesce(max(answer_version),0)+1 into v_version from private.preselection_qa_answer_versions where question_id=v_q.id;
  insert into private.preselection_qa_answer_versions(question_id,answer_version,answer_text,answer_fingerprint,answered_by_account_id)
  values(v_q.id,v_version,v_text,v_fp,v_uid);
  update private.preselection_qa_questions
    set status='ANSWERED_PUBLIC',answered_at=statement_timestamp(),updated_at=statement_timestamp()
    where id=v_q.id;
  perform private.emit_event(
    v_q.asker_account_id,'WORKER','CLARIFICATION_ANSWERED','CLARIFICATION',v_q.id,v_version,
    'Odgovor na pitanje','Stigao je odgovor na Vaše pitanje.',
    'ru4b:clarification:'||v_q.id::text||':answer:'||v_version::text,'NORMAL',
    jsonb_build_object('needId',v_q.need_id,'needRevision',v_q.need_revision,'questionId',v_q.id,'answerVersion',v_version),null
  );
  v_result:=jsonb_build_object('ok',true,'questionId',v_q.id,'status','ANSWERED_PUBLIC','answerVersion',v_version,'edited',v_version>1,'idempotentReplay',false);
  insert into private.preselection_qa_commands(actor_account_id,request_id,command_type,semantic_hash,result)
  values(v_uid,p_request_id,'ANSWER',v_semantic,v_result);
  return v_result;
end;
$function$;

-- public.rpc_ru4b_ask_preselection_question__0c55ad2cb9c35f2d.sql
CREATE OR REPLACE FUNCTION public.rpc_ru4b_ask_preselection_question(p_need_id uuid, p_expected_revision integer, p_question_text text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_need public.needs%rowtype;
  v_text text:=btrim(coalesce(p_question_text,''));
  v_floor text;
  v_fp text;
  v_semantic text;
  v_existing private.preselection_qa_commands%rowtype;
  v_question_id uuid;
  v_result jsonb;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='P0001'; end if;
  if p_request_id is null then raise exception 'REQUEST_ID_REQUIRED' using errcode='P0001'; end if;
  if v_text='' then raise exception 'QUESTION_REQUIRED' using errcode='P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_uid::text || E'\n' || p_request_id::text,4412));
  v_semantic:=encode(extensions.digest(convert_to(jsonb_build_object(
    'command','RU4B_ASK','needId',p_need_id,'expectedRevision',p_expected_revision,'question',v_text
  )::text,'UTF8'),'sha256'),'hex');
  select * into v_existing from private.preselection_qa_commands where actor_account_id=v_uid and request_id=p_request_id;
  if found then
    if v_existing.command_type<>'ASK' or v_existing.semantic_hash<>v_semantic then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='P0001'; end if;
    return v_existing.result || jsonb_build_object('idempotentReplay',true);
  end if;
  select * into v_need from public.needs where id=p_need_id for share;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0001'; end if;
  if v_need.revision<>p_expected_revision then raise exception 'STALE_NEED_REVISION' using errcode='P0001'; end if;
  if v_need.status not in ('PUBLISHED','SELECTION') then raise exception 'NEED_NOT_PUBLIC' using errcode='P0001'; end if;
  if v_need.requester_account_id=v_uid then raise exception 'REQUESTER_CANNOT_ASK_OWN_TASK' using errcode='P0001'; end if;
  if not exists(select 1 from public.app_profiles p where p.account_id=v_uid and p.kind='WORKER' and p.profile_status='ACTIVE') then
    raise exception 'ACTIVE_WORKER_REQUIRED' using errcode='P0001';
  end if;
  perform private.ru4b_assert_block_authority_ready(v_uid,v_need.requester_account_id);
  perform private.ru4b_assert_numeric_policy_v5(v_uid,'QUESTION',p_need_id,p_expected_revision,null,v_text);
  v_floor:=private.ru4b_public_floor_reason(v_text);
  if v_floor is not null then raise exception '%',v_floor using errcode='P0001'; end if;
  v_fp:=private.ru4b_content_fingerprint('QUESTION',p_need_id,p_expected_revision,null,v_text);
  if not private.ru4b_has_exact_policy_allow('QUESTION',p_need_id,p_expected_revision,null,v_fp) then
    raise exception 'PRESELECTION_QA_POLICY_NOT_READY' using errcode='P0001';
  end if;
  insert into private.preselection_qa_questions(need_id,need_revision,asker_account_id,question_text,question_fingerprint,created_at,updated_at)
  values(p_need_id,p_expected_revision,v_uid,v_text,v_fp,clock_timestamp(),clock_timestamp()) returning id into v_question_id;
  perform private.emit_event(
    v_need.requester_account_id,'REQUESTER','CLARIFICATION_CREATED','CLARIFICATION',v_question_id,1,
    'Novo pitanje o Zadatku','Stiglo je anonimno pitanje o Zadatku.',
    'ru4b:clarification:'||v_question_id::text||':created','NORMAL',
    jsonb_build_object('needId',p_need_id,'needRevision',p_expected_revision,'questionId',v_question_id),null
  );
  v_result:=jsonb_build_object('ok',true,'questionId',v_question_id,'status','PENDING_ANSWER','needRevision',p_expected_revision,'idempotentReplay',false);
  insert into private.preselection_qa_commands(actor_account_id,request_id,command_type,semantic_hash,result)
  values(v_uid,p_request_id,'ASK',v_semantic,v_result);
  return v_result;
end;
$function$;

-- public.rpc_submit_agreement_review__642ed64fa116ce6e.sql
CREATE OR REPLACE FUNCTION public.rpc_submit_agreement_review(p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); a public.agreements; r private.agreement_reviews;
 rating_value numeric; tags_value text[]; h text; target_role text; review_deadline timestamptz;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_agreement_id is null or p_target_account_id is null or p_target_account_id=u or p_client_request_id is null
 or jsonb_typeof(p_rating) is distinct from 'number' or length(p_rating::text)>30 then
  raise exception 'REVIEW_INPUT_INVALID' using errcode='22023';
 end if;
 rating_value:=(p_rating#>>'{}')::numeric;
 if rating_value not between 1 and 5 or trunc(rating_value)<>rating_value then
  raise exception 'REVIEW_INPUT_INVALID' using errcode='22023';
 end if;
 if jsonb_typeof(p_tags) is distinct from 'array' then raise exception 'REVIEW_TAGS_INVALID' using errcode='22023'; end if;
 if jsonb_array_length(p_tags)>3 or exists(select 1 from jsonb_array_elements(p_tags) t
  where jsonb_typeof(t.value)<>'string' or not (t.value#>>'{}'=any(private.review_tag_catalog()))) then
  raise exception 'REVIEW_TAGS_INVALID' using errcode='22023';
 end if;
 tags_value:=array(select t.value#>>'{}' from jsonb_array_elements(p_tags) t order by (t.value#>>'{}') collate "C");
 if not private.review_tags_valid(tags_value) then raise exception 'REVIEW_TAGS_INVALID' using errcode='22023'; end if;
 h:=encode(extensions.digest(jsonb_build_object('agreementId',p_agreement_id,'target',p_target_account_id,
  'rating',rating_value::integer,'tags',to_jsonb(tags_value))::text,'sha256'),'hex');
 -- Same successful command remains an immutable read, even after a later block.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:review-command:'||u::text||':'||p_client_request_id::text,9120));
 select * into r from private.agreement_reviews where reviewer_account_id=u and client_request_id=p_client_request_id;
 if found then
  if r.input_hash<>h then raise exception 'REQUEST_ID_REUSED' using errcode='22023'; end if;
  return private.review_receipt(r,true);
 end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id) for share;
 if not found then raise exception 'REVIEW_NOT_ALLOWED' using errcode='42501'; end if;
 if p_target_account_id<>(case when u=a.requester_account_id then a.worker_account_id else a.requester_account_id end) then
  raise exception 'REVIEW_NOT_ALLOWED' using errcode='42501';
 end if;
 -- A successful immutable request replay above remains readable after expiry.
 -- New reviews require the actual current-version completion timestamp.
 review_deadline:=private.agreement_review_deadline_v1(a.id);
 if review_deadline is null then
  raise exception 'REVIEW_NOT_COMPLETED' using errcode='55000';
 end if;
 if statement_timestamp()>=review_deadline then
  raise exception 'REVIEW_WINDOW_CLOSED' using errcode='55000';
 end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:review-agreement:'||a.id::text||':'||u::text,9120));
 if exists(select 1 from private.agreement_reviews where agreement_id=a.id and reviewer_account_id=u) then
  raise exception 'REVIEW_ALREADY_SUBMITTED' using errcode='55000';
 end if;
 -- A block cannot remove the counterpart's completed-work review entitlement.
 -- P8 suppresses ordinary deliveries, including this event, for blocked pairs.
 insert into private.agreement_reviews(agreement_id,reviewer_account_id,target_account_id,rating,tags,client_request_id,input_hash)
 values(a.id,u,p_target_account_id,rating_value::integer,tags_value,p_client_request_id,h) returning * into r;
 perform private.audit_marketplace(u,'AGREEMENT_REVIEW_SUBMITTED','AGREEMENT',a.id,a.current_version,jsonb_build_object('reviewId',r.id));
 target_role:=case when u=a.requester_account_id then 'WORKER' else 'REQUESTER' end;
 perform private.emit_event(p_target_account_id,target_role,'REVIEW_RECEIVED','AGREEMENT',a.id,a.current_version,
  'Nova ocena','Stigla je ocena za završen Dogovor.','agreement-review:'||r.id::text,'NORMAL','{}'::jsonb,null);
 return private.review_receipt(r,false);
end;
$function$;

-- public.rpc_withdraw_response__931308e2792d059b.sql
CREATE OR REPLACE FUNCTION public.rpc_withdraw_response(p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  v_need_id uuid;
  n public.needs;
  r public.marketplace_responses;
  v_command private.response_withdraw_commands;
  v_request_hash text;
  v_result jsonb;
  old_status text;
begin
  if u is null then raise exception using errcode='42501', message='AUTH_REQUIRED'; end if;
  if p_client_request_id is null
     or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception using errcode='22023', message='INVALID_CLIENT_REQUEST_ID';
  end if;

  v_request_hash := encode(sha256(convert_to(jsonb_build_object(
    'responseId', p_response_id,
    'needRevision', p_need_revision,
    'responseVersion', p_response_version,
    'reason', btrim(coalesce(p_reason, ''))
  )::text, 'UTF8')), 'hex');

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(u::text || ':' || p_client_request_id, 7242)
  );

  select * into v_command
    from private.response_withdraw_commands c
   where c.worker_account_id = u
     and c.client_request_id = p_client_request_id;
  if found then
    if v_command.request_hash <> v_request_hash then
      raise exception using errcode='22023', message='IDEMPOTENCY_KEY_REUSED';
    end if;
    return v_command.result || jsonb_build_object('idempotentReplay', true);
  end if;

  -- Discover the parent without locking, then take locks in canonical order:
  -- Need -> Response. Selection and submission use the same order.
  select x.need_id into v_need_id
    from public.marketplace_responses x
   where x.id = p_response_id;
  if not found then raise exception using errcode='P0002', message='RESPONSE_NOT_FOUND'; end if;

  select * into n from public.needs where id = v_need_id for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;

  select * into r from public.marketplace_responses x
   where x.id = p_response_id for update;
  if not found then raise exception using errcode='P0002', message='RESPONSE_NOT_FOUND'; end if;
  if r.need_id <> n.id then
    raise exception using errcode='P0001', message='RESPONSE_NEED_MISMATCH';
  end if;
  if r.worker_account_id <> u then
    raise exception using errcode='42501', message='FORBIDDEN';
  end if;
  if not exists (
    select 1 from public.app_profiles p
     where p.id = r.worker_profile_id
       and p.account_id = u
       and p.kind = 'WORKER'
  ) then
    raise exception using errcode='42501', message='PROFILE_NOT_OWNED_BY_ACCOUNT';
  end if;

  if r.status = 'WITHDRAWN' then
    return jsonb_build_object(
      'responseId', r.id,
      'needId', n.id,
      'needRevision', n.revision,
      'submittedNeedRevision', r.submitted_against_need_revision,
      'version', r.current_version,
      'status', r.status,
      'withdrawnAt', r.withdrawn_at,
      'idempotentReplay', true,
      'authoritative', true
    );
  end if;

  if r.current_version is distinct from p_response_version then
    raise exception using errcode='P0001', message='STALE_REVIEW_REQUIRED';
  end if;

  if not exists (
    select 1
      from public.marketplace_response_versions v
     where v.response_id = r.id
       and v.version = r.current_version
       and v.need_revision = r.submitted_against_need_revision
  ) then
    raise exception using errcode='P0002', message='RESPONSE_VERSION_NOT_FOUND';
  end if;

  -- C12.12: every withdrawal decision binds the latest Need revision reviewed
  -- by the Worker. A live Application must also have been submitted against it;
  -- a STALE Application deliberately retains its older immutable binding.
  if n.revision is distinct from p_need_revision
     or (r.status <> 'STALE'
         and r.submitted_against_need_revision is distinct from p_need_revision) then
    raise exception using errcode='P0001', message='STALE_REVIEW_REQUIRED';
  end if;

  if r.status = 'SELECTED'
     or exists (
       select 1 from public.agreements a
        where a.selected_response_id = r.id
          and a.status in ('CONFIRMED','SUPERSEDED','COMPLETED')
     ) then
    raise exception using errcode='P0001', message='RESPONSE_ALREADY_SELECTED';
  end if;

  if r.status not in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE') then
    raise exception using errcode='22023', message='RESPONSE_NOT_WITHDRAWABLE';
  end if;

  old_status := r.status;

  update public.notification_deliveries d
     set state = 'EXPIRED'
    from public.user_activity_events e
   where d.event_id = e.id
     and e.entity_type = 'RESPONSE'
     and e.entity_id = r.id
     and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE');

  update public.marketplace_responses
     set status = 'WITHDRAWN',
         withdrawn_at = statement_timestamp(),
         selected_at = null
   where id = r.id
   returning * into r;

  -- A DRAFT was never visible to the requester, so withdrawing it emits no
  -- cross-party event. Submitted history remains visible and versioned.
  if old_status <> 'DRAFT' then
    perform private.emit_event(
      n.requester_account_id,
      'REQUESTER',
      'RESPONSE_WITHDRAWN',
      'RESPONSE',
      r.id,
      r.current_version,
      'Prijava je povučena',
      'Jedna prijava za Vaš Zadatak je povučena.',
      'response-withdrawn:' || r.id::text || ':' || r.current_version::text,
      'NORMAL',
      jsonb_build_object('needId', n.id, 'needRevision', n.revision),
      null
    );
  end if;

  -- Withdrawal can reopen capacity. Wake dispatch only while the Need can still
  -- accept a replacement; an elapsed deadline must never schedule new work.
  if n.status in ('PUBLISHED','SELECTION')
     and private.need_search_time_admitted_v1(n.id,statement_timestamp())
     and public.fn_need_covered_slots(n.id) < n.required_slots then
    perform private.enqueue_dispatch(n.id, statement_timestamp());
  end if;

  perform private.audit_marketplace(
    u,
    'RESPONSE_WITHDRAWN',
    'RESPONSE',
    r.id,
    r.current_version,
    jsonb_build_object(
      'needId', n.id,
      'needRevision', n.revision,
      'submittedNeedRevision', r.submitted_against_need_revision,
      'clientRequestId', p_client_request_id,
      'reason', left(btrim(coalesce(p_reason, '')), 300)
    )
  );

  v_result := jsonb_build_object(
    'responseId', r.id,
    'needId', n.id,
    'needRevision', n.revision,
    'submittedNeedRevision', r.submitted_against_need_revision,
    'version', r.current_version,
    'status', r.status,
    'withdrawnAt', r.withdrawn_at,
    'idempotentReplay', false,
    'authoritative', true
  );

  insert into private.response_withdraw_commands (
    worker_account_id, client_request_id, request_hash,
    response_id, response_version, result
  ) values (
    u, p_client_request_id, v_request_hash,
    r.id, r.current_version, v_result
  );

  return v_result;
end;
$function$;

-- public.rpc_submit_agreement_review_v2__32eb35d1817730dd.sql
CREATE OR REPLACE FUNCTION public.rpc_submit_agreement_review_v2(p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid, p_comment jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); a public.agreements; r private.agreement_reviews;
 rating_value numeric; tags_value text[]; h text; target_role text; review_deadline timestamptz;
 comment_value text; comment_sha text; stored_comment text; stored_sha text;
begin
 -- D12: the legacy review command (same auth, validation order, locks, eligibility, star hash, audit row and REVIEW_RECEIVED event, byte for byte in behaviour) plus ONE optional comment
 -- that is stored in the SAME transaction as the stars and never later. The legacy function stays untouched and keeps serving every installed build.
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_agreement_id is null or p_target_account_id is null or p_target_account_id=u or p_client_request_id is null
 or jsonb_typeof(p_rating) is distinct from 'number' or length(p_rating::text)>30 then
  raise exception 'REVIEW_INPUT_INVALID' using errcode='22023';
 end if;
 rating_value:=(p_rating#>>'{}')::numeric;
 if rating_value not between 1 and 5 or trunc(rating_value)<>rating_value then
  raise exception 'REVIEW_INPUT_INVALID' using errcode='22023';
 end if;
 if jsonb_typeof(p_tags) is distinct from 'array' then raise exception 'REVIEW_TAGS_INVALID' using errcode='22023'; end if;
 if jsonb_array_length(p_tags)>3 or exists(select 1 from jsonb_array_elements(p_tags) t
  where jsonb_typeof(t.value)<>'string' or not (t.value#>>'{}'=any(private.review_tag_catalog()))) then
  raise exception 'REVIEW_TAGS_INVALID' using errcode='22023';
 end if;
 tags_value:=array(select t.value#>>'{}' from jsonb_array_elements(p_tags) t order by (t.value#>>'{}') collate "C");
 if not private.review_tags_valid(tags_value) then raise exception 'REVIEW_TAGS_INVALID' using errcode='22023'; end if;
 -- The star hash keeps the legacy formula exactly (so every stored hash and every replay through either function stays compatible); the comment is bound by its own digest in its own row.
 h:=encode(extensions.digest(jsonb_build_object('agreementId',p_agreement_id,'target',p_target_account_id,
  'rating',rating_value::integer,'tags',to_jsonb(tags_value))::text,'sha256'),'hex');
 comment_value:=private.review_comment_input_v1(p_comment);
 comment_sha:=case when comment_value is null then null else encode(extensions.digest(convert_to(comment_value,'UTF8'),'sha256'),'hex') end;
 -- Same successful command remains an immutable read, even after a later block.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:review-command:'||u::text||':'||p_client_request_id::text,9120));
 select * into r from private.agreement_reviews where reviewer_account_id=u and client_request_id=p_client_request_id;
 if found then
  if r.input_hash<>h then raise exception 'REQUEST_ID_REUSED' using errcode='22023'; end if;
  -- A comment that differs from the stored one (or one added to a stored star-only review) is another command under the same id.
  select c.comment,c.comment_sha256 into stored_comment,stored_sha from private.agreement_review_comments_v1 c where c.review_id=r.id;
  if stored_sha is distinct from comment_sha then raise exception 'REQUEST_ID_REUSED' using errcode='22023'; end if;
  return private.review_receipt(r,true)||jsonb_build_object('comment',stored_comment);
 end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id) for share;
 if not found then raise exception 'REVIEW_NOT_ALLOWED' using errcode='42501'; end if;
 if p_target_account_id<>(case when u=a.requester_account_id then a.worker_account_id else a.requester_account_id end) then
  raise exception 'REVIEW_NOT_ALLOWED' using errcode='42501';
 end if;
 -- A successful immutable request replay above remains readable after expiry.
 -- New reviews require the actual current-version completion timestamp.
 review_deadline:=private.agreement_review_deadline_v1(a.id);
 if review_deadline is null then
  raise exception 'REVIEW_NOT_COMPLETED' using errcode='55000';
 end if;
 if statement_timestamp()>=review_deadline then
  raise exception 'REVIEW_WINDOW_CLOSED' using errcode='55000';
 end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:review-agreement:'||a.id::text||':'||u::text,9120));
 if exists(select 1 from private.agreement_reviews where agreement_id=a.id and reviewer_account_id=u) then
  raise exception 'REVIEW_ALREADY_SUBMITTED' using errcode='55000';
 end if;
 -- A block cannot remove the counterpart's completed-work review entitlement (stars and comment alike; a refusal would reveal the block).
 -- P8 suppresses ordinary deliveries, including this event, for blocked pairs. The comment is hidden from readers while the pair is blocked, at read time.
 insert into private.agreement_reviews(agreement_id,reviewer_account_id,target_account_id,rating,tags,client_request_id,input_hash)
 values(a.id,u,p_target_account_id,rating_value::integer,tags_value,p_client_request_id,h) returning * into r;
 if comment_value is not null then
  insert into private.agreement_review_comments_v1(review_id,author_account_id,target_account_id,comment,comment_sha256,created_at)
  values(r.id,r.reviewer_account_id,r.target_account_id,comment_value,comment_sha,r.created_at);
 end if;
 perform private.audit_marketplace(u,'AGREEMENT_REVIEW_SUBMITTED','AGREEMENT',a.id,a.current_version,jsonb_build_object('reviewId',r.id));
 target_role:=case when u=a.requester_account_id then 'WORKER' else 'REQUESTER' end;
 perform private.emit_event(p_target_account_id,target_role,'REVIEW_RECEIVED','AGREEMENT',a.id,a.current_version,
  'Nova ocena','Stigla je ocena za završen Dogovor.','agreement-review:'||r.id::text,'NORMAL','{}'::jsonb,null);
 return private.review_receipt(r,false)||jsonb_build_object('comment',comment_value);
end;
$function$;

-- Quiet hours are now evaluated by push_preference_suppression_v1 for both
-- emission and the send recheck. The old helper has no current SQL caller.
drop function private.in_quiet_hours(public.notification_preferences);
drop function private.notification_copy_v5(text);
COMMIT;
