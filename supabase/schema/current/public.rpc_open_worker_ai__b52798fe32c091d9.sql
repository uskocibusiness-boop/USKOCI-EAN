CREATE OR REPLACE FUNCTION public.rpc_open_worker_ai(p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); cid uuid; pid uuid; candidate jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023'; end if;
 perform private.closure_assert_open(u);
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-open:'||u::text,0));
 select s.conversation_id into cid from private.worker_ai_sessions s where s.account_id=u and s.open_request_id=p_client_request_id;
 if cid is not null then return private.worker_ai_document(cid); end if;
 select s.conversation_id into cid from private.worker_ai_sessions s join public.ai_conversations c on c.id=s.conversation_id
  where s.account_id=u and c.status='OPEN' order by s.created_at desc limit 1;
 if cid is not null then return private.worker_ai_document(cid); end if;
 select id into pid from public.app_profiles where account_id=u and kind='WORKER' for update;
 candidate:=private.worker_ai_initial(u); pid:=coalesce(pid,extensions.gen_random_uuid());
 insert into public.ai_conversations(account_id,purpose) values(u,'PROFILE') returning id into cid;
 insert into private.worker_ai_sessions(conversation_id,account_id,open_request_id,profile_id,base_hash,candidate)
 values(cid,u,p_client_request_id,pid,private.worker_ai_source_hash(u),candidate);
 return private.worker_ai_document(cid);
end $function$
