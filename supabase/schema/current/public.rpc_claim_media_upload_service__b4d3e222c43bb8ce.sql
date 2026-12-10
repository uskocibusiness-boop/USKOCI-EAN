CREATE OR REPLACE FUNCTION public.rpc_claim_media_upload_service(p_account_id uuid, p_scope text, p_target_id uuid, p_client_request_id uuid, p_input_sha256 text, p_input_bytes integer, p_input_type text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; c public.ai_conversations; refs text[]; avatar_marker text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_account_id is null or p_target_id is null or p_client_request_id is null or p_scope is null or p_scope not in('TASK','AVATAR')
  or p_input_sha256 is null or p_input_sha256!~'^[a-f0-9]{64}$' or p_input_bytes is null or p_input_bytes not between 1 and 10485760
  or p_input_type is null or p_input_type not in('image/jpeg','image/png','image/webp') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023'; end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('uskoci:media-upload:'||p_account_id::text||':'||p_client_request_id::text,130));
 if exists(select 1 from private.owned_media_assets x where x.account_id=p_account_id and x.client_request_id=p_client_request_id and x.state='CANCELLED') then raise exception 'MEDIA_COMMAND_CANCELLED' using errcode='55000'; end if;
 select * into a from private.owned_media_assets where account_id=p_account_id and client_request_id=p_client_request_id;
 if found then
  if a.scope is distinct from p_scope or coalesce(a.conversation_id,a.profile_id) is distinct from p_target_id or a.input_sha256 is distinct from p_input_sha256
   or a.input_bytes is distinct from p_input_bytes or a.input_type is distinct from p_input_type then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
  return jsonb_build_object('acquired',false,'attemptId',null,'asset',private.media_asset_document(a),'staged',case when a.state='STAGED' then
   jsonb_build_object('path',a.storage_path,'sha256',a.sanitized_sha256,'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome) else null end);
 end if;
 if p_scope='TASK' then
  c:=private.media_assert_task_edit(p_account_id,p_target_id); refs:=private.media_task_refs(c.id);
  if cardinality(refs)+(select count(*) from private.owned_media_assets where conversation_id=c.id and selected and state in('PROCESSING','STAGED'))>=6
   then raise exception 'MEDIA_LIMIT_REACHED' using errcode='22023'; end if;
 else
  perform 1 from public.app_profiles where id=p_target_id and account_id=p_account_id and profile_status in('DRAFT','ACTIVE') for update;
  if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
  if exists(select 1 from private.owned_media_assets where profile_id=p_target_id and selected and state in('PROCESSING','STAGED'))
   then raise exception 'MEDIA_UPLOAD_PENDING' using errcode='55000'; end if;
  select encode(extensions.digest((to_jsonb(p)-ARRAY['worker_dispatch_eligible_since','worker_dispatch_clock_source'])::text,'sha256'),'hex') into avatar_marker from public.app_profiles p where p.id=p_target_id;
 end if;
 insert into private.owned_media_assets(account_id,scope,conversation_id,profile_id,client_request_id,input_sha256,input_bytes,input_type,avatar_source_marker)
 values(p_account_id,p_scope,case when p_scope='TASK' then p_target_id end,case when p_scope='AVATAR' then p_target_id end,p_client_request_id,p_input_sha256,p_input_bytes,p_input_type,avatar_marker) returning * into a;
 return jsonb_build_object('acquired',true,'attemptId',a.attempt_id,'asset',private.media_asset_document(a),'staged',null);
end $function$
