CREATE OR REPLACE FUNCTION public.rpc_remove_task_photo(p_conversation_id uuid, p_asset_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; a private.owned_media_assets; refs text[];
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 c:=private.media_assert_task_edit(auth.uid(),p_conversation_id); refs:=private.media_task_refs(c.id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=auth.uid() and scope='TASK' for update;
 if not found or (a.conversation_id<>c.id and not(a.storage_path=any(refs))) then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if a.conversation_id=c.id then update private.owned_media_assets set selected=false where id=a.id; end if;
 perform private.media_write_task_refs(c,array_remove(refs,a.storage_path));
 return public.rpc_read_task_photos(c.id);
end $function$
