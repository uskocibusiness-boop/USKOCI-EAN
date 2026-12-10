CREATE OR REPLACE FUNCTION public.rpc_cancel_media_upload(p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid := auth.uid(); c public.ai_conversations; a private.owned_media_assets; v_previous text;
begin
 if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if p_conversation_id is null or p_client_request_id is null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023'; end if;
 perform private.closure_assert_open(v_uid);
 -- Only the owner's own intake conversation may host the command. This is not an editability check: a draft
 -- that can no longer be edited may still retire an unconfirmed command identity.
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=v_uid;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 -- Same lock as the service claim: a delayed first send with this key waits here and then meets the tombstone.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:media-upload:'||v_uid::text||':'||p_client_request_id::text,130));
 -- RC02: preserve claim's advisory-first order, then lock conversation before asset.
 -- Re-read ownership under the lock; cancellation still does not require an editable draft.
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=v_uid for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 select * into a from private.owned_media_assets where account_id=v_uid and client_request_id=p_client_request_id for update;
 if not found then
  insert into private.owned_media_assets(account_id,scope,conversation_id,client_request_id,state,selected,dispatch_state)
  values(v_uid,'TASK',c.id,p_client_request_id,'CANCELLED',false,'NOT_DISPATCHED');
  return jsonb_build_object('accountId',v_uid,'conversationId',c.id,'clientRequestId',p_client_request_id,
   'previousState',null,'assetId',null,'selected',false,'cancelled',true,'authoritative',true);
 end if;
 if a.scope<>'TASK' or a.conversation_id is distinct from c.id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409'; end if;
 if a.state='CANCELLED' then
  return jsonb_build_object('accountId',v_uid,'conversationId',c.id,'clientRequestId',p_client_request_id,
   'previousState',null,'assetId',null,'selected',false,'cancelled',true,'authoritative',true);
 end if;
 v_previous := a.state;
 if a.state='READY' then
  -- An admitted photograph leaves the draft through the existing removal writer (refs plus selected=false);
  -- no Storage object is deleted here.
  perform public.rpc_remove_task_photo(a.conversation_id,a.id);
 elsif a.selected then
  -- PROCESSING/STAGED: the dispatch may still settle, but it can never select this photograph into the draft.
  -- FAILED is already retired.
  update private.owned_media_assets set selected=false where id=a.id;
 end if;
 select * into a from private.owned_media_assets where id=a.id;
 return jsonb_build_object('accountId',v_uid,'conversationId',a.conversation_id,'clientRequestId',a.client_request_id,
  'previousState',v_previous,'assetId',a.id,'selected',a.selected,'cancelled',true,'authoritative',true);
end $function$
