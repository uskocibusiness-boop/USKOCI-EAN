CREATE OR REPLACE FUNCTION public.rpc_ai_abandon_need_conversation_v2(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare actor uuid:=auth.uid();c public.ai_conversations;replayed boolean;
begin
 if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||actor::text,0));
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=actor for update;
 if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 if c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' or c.bound_need_id is not null
 or c.need_edit_base_fingerprint is not null or c.status not in('OPEN','ABANDONED')
 then raise exception 'CONVERSATION_NOT_ABANDONABLE' using errcode='P0001';end if;
 replayed:=c.status='ABANDONED';
 if not replayed then
  update public.ai_conversations set status='ABANDONED' where id=c.id;
  update private.ai_need_turn_commands set state='FAILED',updated_at=clock_timestamp() where conversation_id=c.id and state='PROCESSING';
 end if;
 return jsonb_build_object('conversationId',c.id,'status','ABANDONED','authoritative',true,'idempotentReplay',replayed);
end $function$
