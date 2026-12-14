CREATE OR REPLACE FUNCTION private.closure_guard_owned_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r jsonb; prior jsonb; a uuid; b uuid;
begin

 IF TG_OP IN('UPDATE','DELETE') AND private.retention_core_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 -- Existing private queue, exact admitted CORE subject. Closed accounts are
 -- eligible only for this approved lifetime; every live closure still blocks.
 IF TG_TABLE_SCHEMA='private' AND TG_TABLE_NAME='retention_jobs' AND TG_OP IN('INSERT','UPDATE')
 AND to_jsonb(NEW)->>'dataset'='AGREEMENT_CORE' AND to_jsonb(NEW)->>'status'='CLAIMED'
 AND coalesce(private.retention_core_job_admitted(to_jsonb(NEW)),false) THEN RETURN NEW;END IF;
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 r:=case when tg_op='DELETE' then to_jsonb(old) else to_jsonb(new) end;
 prior:=case when tg_op='INSERT' then '{}'::jsonb else to_jsonb(old) end;
 if tg_table_name='needs' and tg_op='UPDATE' and (r->>'status') is distinct from (prior->>'status') and (r->>'status') in('CANCELLED','COMPLETED','EXPIRED','ARCHIVED') then return new; end if;
 if tg_table_name='marketplace_responses' and tg_op='UPDATE' and (r->>'status') is distinct from (prior->>'status') and (r->>'status') in('WITHDRAWN','EXPIRED','NOT_SELECTED','STALE') then return new; end if;
 if tg_table_name='agreements' and tg_op='UPDATE' and (r->>'status') is distinct from (prior->>'status') and (r->>'status') in('CANCELLED','COMPLETED') then return new; end if;
 if tg_table_name='agreement_versions' and tg_op='UPDATE' and (r->>'status')='CANCELLED' then return new; end if;
 if tg_table_name='agreement_change_proposals' and tg_op='UPDATE' and (r->>'status') not in('PENDING','ACCEPTED') then return new; end if;
 if tg_table_name='access_grants' and tg_op='UPDATE' and (r->>'status')='REVOKED' then return new; end if;
 if tg_table_name='notification_push_devices' and tg_op='UPDATE' and (r->>'active')::boolean is false
  and (r->>'user_id')=(prior->>'user_id') and (r->>'expo_push_token')=(prior->>'expo_push_token') and (r->>'platform')=(prior->>'platform') then return new; end if;
 if tg_table_name='ai_need_turn_commands' and tg_op='UPDATE' and (prior->>'state')='PROCESSING' and (r->>'state') in('SUCCEEDED','FAILED') then return new; end if;
 -- Export remains a separate request/read/cancel capability; only a new
 -- processing claim is fenced. Existing attempts can settle without new work.
 if tg_table_name='data_export_requests' and (r->>'status')<>'PROCESSING' then
  if tg_op='DELETE' then return old; end if; return new;
 end if;
 if tg_table_name='retention_jobs' and (r->>'status')<>'CLAIMED' then return new; end if;
 if tg_argv[0]='ACCOUNT' then a:=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='PROFILE' then select account_id into a from public.app_profiles where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='NEED' then select requester_account_id into a from public.needs where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='CONVERSATION' then select account_id into a from public.ai_conversations where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='PAIR' then a:=(r->>tg_argv[1])::uuid;b:=(r->>tg_argv[2])::uuid;
 elsif tg_argv[0]='AGREEMENT' then select requester_account_id,worker_account_id into a,b from public.agreements where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='RESPONSE' then select n.requester_account_id,m.worker_account_id into a,b from public.marketplace_responses m join public.needs n on n.id=m.need_id where m.id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='APPLICATION' then select requester_account_id into a from public.needs where id=(r->>'need_id')::uuid;b:=(r->>'worker_account_id')::uuid;
 else raise exception 'CLOSURE_CONTEXT_INVALID' using errcode='42501'; end if;
 perform private.closure_assert_open(a,b);
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$function$;



CREATE OR REPLACE FUNCTION private.safety_guard_interaction_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.agreements; other uuid;
begin

 IF TG_OP IN('UPDATE','DELETE') AND private.retention_core_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_table_name='marketplace_responses' then
  if new.status not in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED') then return new; end if;
  select requester_account_id into other from public.needs where id=new.need_id;
  perform private.safety_assert_pair(new.worker_account_id,other);
 elsif tg_table_name='agreements' then
  perform private.safety_assert_pair(new.requester_account_id,new.worker_account_id);
 elsif tg_table_name='agreement_messages' then
  select * into a from public.agreements where id=new.agreement_id;
  perform private.safety_assert_pair(a.requester_account_id,a.worker_account_id);
 elsif tg_table_name='agreement_change_proposals' then
  if tg_op='UPDATE' and new.status<>'ACCEPTED' then return new; end if;
  select * into a from public.agreements where id=new.agreement_id;
  perform private.safety_assert_pair(a.requester_account_id,a.worker_account_id);
 elsif tg_table_name='access_grants' then
  if new.status<>'GRANTED' then return new; end if;
  perform private.safety_assert_pair(new.granted_by_account_id,new.granted_to_account_id);
 end if;
 return new;
end;
$function$;



CREATE OR REPLACE FUNCTION private.set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin

 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE') AND private.retention_core_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;
 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  new.updated_at := statement_timestamp();
  return new;
end;
$function$;



CREATE OR REPLACE FUNCTION private.media_evidence_immutable_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin

 IF TG_OP IN('UPDATE','DELETE') AND private.retention_core_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 raise exception 'MEDIA_EVIDENCE_IMMUTABLE' using errcode='55000';end $function$;


