CREATE OR REPLACE FUNCTION public.rpc_read_task_photos(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; refs text[]; photos jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=auth.uid();
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 refs:=private.media_task_refs(c.id);
 select coalesce(jsonb_agg(private.media_asset_document(a)||jsonb_build_object('selected',a.storage_path=any(refs) or (a.conversation_id=c.id and a.selected and a.state in('PROCESSING','STAGED'))) order by a.created_at,a.id),'[]'::jsonb)
 into photos from private.owned_media_assets a where a.account_id=auth.uid() and a.scope='TASK'
  and (a.storage_path=any(refs) or (a.conversation_id=c.id and a.selected and a.state in('PROCESSING','STAGED')));
 return jsonb_build_object('conversationId',c.id,'accountId',auth.uid(),'photos',photos,'ready',private.media_refs_ready(auth.uid(),refs)
  and not exists(select 1 from private.owned_media_assets where conversation_id=c.id and selected and state in('PROCESSING','STAGED')),'authoritative',true);
end $function$
