CREATE OR REPLACE FUNCTION public.rpc_support_submit_v5(p_expected_user_id uuid, p_client_request_id uuid, p_kind text, p_case_id uuid, p_expected_revision integer, p_payload_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);p jsonb;c private.support_cases_v5;cmd private.support_commands_v5;
 g integer;h text;body text;ev private.support_events_v5;d private.support_decisions_v5;ap private.support_appeals_v5;
 ctx jsonb;ref jsonb;snapshot jsonb;refs jsonb:='[]';evidence_ids uuid[]:='{}';eid uuid;v_ordinary boolean;owner_id uuid;role_name text;next_status text;r jsonb;
begin
 if p_client_request_id is null or p_kind is null or p_kind not in('CREATE','AUTHOR_REPLY','CLAIM','OPERATOR_REPLY','REQUEST_INFO','DECIDE','APPEAL','CLAIM_APPEAL','DECIDE_APPEAL','CLOSE')
 or p_payload_text is null or octet_length(p_payload_text)>65536
 or (p_kind='CREATE' and (p_case_id is not null or p_expected_revision is not null))
 or (p_kind<>'CREATE' and (p_case_id is null or p_expected_revision is null or p_expected_revision<1 or p_expected_revision>=2147483646)) then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
 begin p:=p_payload_text::jsonb;exception when data_exception then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end;
 if jsonb_typeof(p) is distinct from 'object' then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
 -- Hash the actual UTF8 transport and its typed scope, never PostgreSQL's
 -- reserialized JSONB whitespace. No plaintext is retained in the command.
 h:=encode(extensions.digest(convert_to(p_kind||E'\n'||coalesce(p_case_id::text,'')||E'\n'||coalesce(p_expected_revision::text,'')||E'\n'||p_payload_text,'UTF8'),'sha256'),'hex');
 select account_id into owner_id from private.support_cases_v5 where id=p_case_id;
 perform private.support_safe_exit_v5(u,owner_id);
 -- Private-test writes share one short transaction barrier. This also orders
 -- different selected media owners and exact grant revocation without lock upgrades.
 perform pg_advisory_xact_lock(private.support_operator_key_v5());g:=private.support_operator_revision_v5(u);
 perform pg_advisory_xact_lock(private.support_command_key_v5(u,p_client_request_id));perform private.support_auth_v5(u);
 select * into cmd from private.support_commands_v5 where account_id=u and client_request_id=p_client_request_id;
 if found then
  if cmd.state='COMMITTED' and cmd.input_sha256<>h then raise exception 'SUPPORT_KEY_REUSED' using errcode='22023';end if;
  return private.support_command_document_v5(u,p_client_request_id);
 end if;
 -- One actor quota lock serializes different keys; exact replay above is free.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:support:quota:'||u::text,10143));
 if p_kind='CREATE' then
  if p-array['channel','topic','title','body','desiredOutcome','context','evidence']<>'{}' or not(p?&array['channel','topic','title','body','desiredOutcome','context','evidence'])
  or jsonb_typeof(p->'channel') is distinct from 'string' or jsonb_typeof(p->'topic') is distinct from 'string'
  or jsonb_typeof(p->'title') is distinct from 'string' or length(btrim(p->>'title')) not between 1 and 200 or octet_length(p->>'title')>800
  or (p->'desiredOutcome'<>'null' and (jsonb_typeof(p->'desiredOutcome')<>'string' or length(p->>'desiredOutcome')>1000 or octet_length(p->>'desiredOutcome')>4000))
  or jsonb_typeof(p->'evidence') is distinct from 'array' or jsonb_array_length(p->'evidence')>50 then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
  if not((p->>'channel'='SERVICE' and p->>'topic' in('TECHNICAL','SERVICE_COMPLAINT','OTHER'))
   or(p->>'channel'='TASK' and p->>'topic' in('COLLABORATION','NO_SHOW','PUBLICATION_REVIEW'))
   or(p->>'channel'='LEGAL_PRIVACY' and p->>'topic' in('CONTENT_NOTICE','PRIVACY_RIGHTS')))
  then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
  v_ordinary:=p->>'topic'<>'PRIVACY_RIGHTS';
  if v_ordinary then
   if (select count(*) from private.support_cases_v5 where account_id=u and ordinary and created_at>clock_timestamp()-interval '24 hours')>=5 then raise exception 'SUPPORT_CASE_DAILY_LIMIT' using errcode='54000';end if;
   if exists(select 1 from private.support_cases_v5 where account_id=u and ordinary and created_at>clock_timestamp()-interval '60 seconds') then raise exception 'SUPPORT_CREATE_COOLDOWN' using errcode='54000';end if;
  end if;
  ctx:=case when p->'context'='null' then '{}'::jsonb else private.support_reference_v5(u,p->'context') end;
  if (p->>'topic' in('COLLABORATION','NO_SHOW') and ctx->>'kind' is distinct from 'AGREEMENT')
  or(p->>'topic'='PUBLICATION_REVIEW' and ctx->>'kind' is distinct from 'TASK_REVIEW')
  then raise exception 'SUPPORT_CONTEXT_REQUIRED' using errcode='22023';end if;
  refs:=p->'evidence';body:=p->>'body';role_name:='AUTHOR';next_status:='RECEIVED';
 else
  select * into c from private.support_cases_v5 where id=p_case_id for update;
  if not found or (c.account_id<>u and g is null) then raise exception 'SUPPORT_CASE_NOT_AVAILABLE' using errcode='42501';end if;
  if c.revision<>p_expected_revision or c.sequence>=9007199254740990 then raise exception 'SUPPORT_REVISION_STALE' using errcode='PT409';end if;
  if not(p_kind=any(private.support_allowed_actions_v5(c,u,g))) then raise exception 'SUPPORT_ACTION_NOT_AVAILABLE' using errcode='42501';end if;
  role_name:=case when c.account_id=u then 'AUTHOR' else 'OPERATOR' end;next_status:=c.status;
  if p_kind='AUTHOR_REPLY' then
   if p-array['body','evidence']<>'{}' or not(p?&array['body','evidence']) or jsonb_typeof(p->'evidence') is distinct from 'array' or jsonb_array_length(p->'evidence')>50 then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
   if c.ordinary and (select count(*) from private.support_events_v5 e join private.support_cases_v5 z on z.id=e.case_id where e.actor_account_id=u and e.kind='AUTHOR_REPLY' and z.ordinary and e.created_at>clock_timestamp()-interval '24 hours')>=50 then raise exception 'SUPPORT_REPLY_DAILY_LIMIT' using errcode='54000';end if;
   body:=p->>'body';refs:=p->'evidence';next_status:=case when c.status='RECEIVED' then 'RECEIVED' else 'IN_REVIEW' end;
  elsif p_kind in('OPERATOR_REPLY','REQUEST_INFO') then
   if p-array['body']<>'{}' or not(p?'body') then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
   body:=p->>'body';if p_kind='REQUEST_INFO' then next_status:='WAITING_FOR_AUTHOR';end if;
  elsif p_kind='CLAIM' then
   if p<>'{}' then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;next_status:='IN_REVIEW';
  elsif p_kind='CLOSE' then
   if p<>'{}' then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;next_status:='CLOSED';
  elsif p_kind='APPEAL' then
   if p-array['decisionId','body']<>'{}' or not(p?&array['decisionId','body']) or coalesce(p->>'decisionId','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
   select * into d from private.support_decisions_v5 where id=(p->>'decisionId')::uuid and case_id=c.id;
   if not found then raise exception 'SUPPORT_DECISION_NOT_AVAILABLE' using errcode='42501';end if;
   if exists(select 1 from private.support_appeals_v5 where decision_id=d.id and status<>'DECIDED') then raise exception 'SUPPORT_APPEAL_ALREADY_OPEN' using errcode='PT409';end if;
   insert into private.support_appeals_v5(case_id,decision_id,account_id) values(c.id,d.id,u) returning * into ap;
   body:=p->>'body';next_status:='RECEIVED';
  elsif p_kind='CLAIM_APPEAL' then
   if p-array['appealId']<>'{}' or not(p?'appealId') or coalesce(p->>'appealId','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
   update private.support_appeals_v5 set status='IN_REVIEW' where id=(p->>'appealId')::uuid and case_id=c.id and status='RECEIVED' returning * into ap;
   if not found then raise exception 'SUPPORT_APPEAL_NOT_AVAILABLE' using errcode='42501';end if;next_status:='IN_REVIEW';
  elsif p_kind in('DECIDE','DECIDE_APPEAL') then
   if p-array['outcome','reasonCode','body','evidenceIds','appealId']<>'{}' or not(p?&array['outcome','reasonCode','body','evidenceIds','appealId'])
   or jsonb_typeof(p->'outcome') is distinct from 'string' or p->>'outcome' not in('ACCEPTED','REJECTED')
   or jsonb_typeof(p->'reasonCode') is distinct from 'string' or (p->>'reasonCode')!~'^[A-Z][A-Z0-9_]{0,63}$'
   or jsonb_typeof(p->'evidenceIds') is distinct from 'array' or jsonb_array_length(p->'evidenceIds')>50 then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
   for ref in select value from jsonb_array_elements(p->'evidenceIds') loop
    if jsonb_typeof(ref)<>'string' or (ref#>>'{}')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
    eid:=(ref#>>'{}')::uuid;if eid=any(evidence_ids) or not exists(select 1 from private.support_evidence_v5 where id=eid and case_id=c.id) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;evidence_ids:=array_append(evidence_ids,eid);
   end loop;
   if p_kind='DECIDE_APPEAL' then
    if coalesce(p->>'appealId','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
    select * into ap from private.support_appeals_v5 where id=(p->>'appealId')::uuid and case_id=c.id and status='IN_REVIEW';
    if not found then raise exception 'SUPPORT_APPEAL_NOT_AVAILABLE' using errcode='42501';end if;
   elsif p->'appealId'<>'null' then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
   body:=p->>'body';next_status:='DECIDED';
  end if;
 end if;
 if p_kind in('CREATE','AUTHOR_REPLY','OPERATOR_REPLY','REQUEST_INFO','DECIDE','DECIDE_APPEAL','APPEAL')
 and(jsonb_typeof(p->'body') is distinct from 'string' or length(btrim(body)) not between 1 and 4000 or octet_length(body)>16000) then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
 body:=btrim(body);
 if p_kind='CREATE' then
  insert into private.support_cases_v5(account_id,channel,topic,title,desired_outcome,context,ordinary)
  values(u,p->>'channel',p->>'topic',btrim(p->>'title'),p->>'desiredOutcome',ctx,v_ordinary) returning * into c;
  perform private.support_capture_media_v5(c.id,c.revision,ctx);
 else
  update private.support_cases_v5 set status=next_status,revision=revision+1,sequence=sequence+1,updated_at=clock_timestamp() where id=c.id returning * into c;
 end if;
 if p_kind in('DECIDE','DECIDE_APPEAL') then
  insert into private.support_decisions_v5(case_id,case_revision,operator_account_id,grant_revision,outcome,reason_code,explanation,evidence_ids,prior_decision_id)
  values(c.id,c.revision,u,g,p->>'outcome',p->>'reasonCode',body,evidence_ids,ap.decision_id) returning * into d;
  if ap.id is not null then update private.support_appeals_v5 set status='DECIDED',decision_result_id=d.id where id=ap.id;end if;
 end if;
 insert into private.support_events_v5(case_id,sequence,actor_account_id,author_role,kind,body,decision_id,appeal_id)
 values(c.id,c.sequence,u,role_name,p_kind,body,d.id,ap.id) returning * into ev;
 for ref in select value from jsonb_array_elements(refs) loop
  snapshot:=private.support_reference_v5(u,ref);
  perform private.support_capture_media_v5(c.id,c.revision,snapshot);
  insert into private.support_evidence_v5(case_id,event_id,submitted_by_account_id,source_kind,source_id,source_revision,snapshot,snapshot_sha256)
  values(c.id,ev.id,u,snapshot->>'kind',(snapshot->>'id')::uuid,(snapshot->>'revision')::integer,snapshot,encode(extensions.digest(snapshot::text,'sha256'),'hex'));
 end loop;
 if c.safety_report_id is not null then update private.safety_reports set status=case when next_status='CLOSED' then 'RESOLVED' when next_status='RECEIVED' then 'RECEIVED' else 'IN_REVIEW' end where id=c.safety_report_id;end if;
 if role_name='OPERATOR' then insert into private.support_operator_audit_v5(actor_account_id,action,case_id,grant_revision) values(u,p_kind,c.id,g);end if;
 perform private.support_auth_v5(u);
 r:=jsonb_build_object('accountId',u,'clientRequestId',p_client_request_id,'kind',p_kind,'caseId',c.id,'caseNumber',c.case_number::text,
 'expectedRevision',p_expected_revision,'inputSha256',h,'eventId',ev.id,'sequence',ev.sequence::text,'caseRevision',c.revision,'createdAt',ev.created_at,'authoritative',true);
 insert into private.support_commands_v5(account_id,client_request_id,kind,input_sha256,expected_revision,state,case_id,receipt) values(u,p_client_request_id,p_kind,h,p_expected_revision,'COMMITTED',c.id,r);
 return private.support_command_document_v5(u,p_client_request_id);
end $function$
