CREATE OR REPLACE FUNCTION public.rpc_complete_media_upload_service(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; c public.ai_conversations; refs text[];
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 -- Match conversation -> asset ordering with removal and final review.
 if a.scope='TASK' then select * into c from public.ai_conversations where id=a.conversation_id and account_id=p_account_id for update;
 else perform 1 from public.app_profiles where id=a.profile_id and account_id=p_account_id for update; end if;
 select * into a from private.owned_media_assets where id=p_asset_id for update;
 if a.state not in('STAGED','READY') or a.sanitized_sha256 is distinct from p_storage_sha256 or a.dispatch_state<>'SETTLED' or a.dispatch_outcome<>'STORED'
 then raise exception 'MEDIA_STORAGE_UNCONFIRMED' using errcode='PT409'; end if;
 if a.state='READY' then return private.media_asset_document(a); end if;
 update private.owned_media_assets set state='READY',selected=case when scope='TASK' and (c.id is null or c.status<>'OPEN') then false else selected end where id=a.id returning * into a;
 if a.scope='TASK' and a.selected then
  refs:=private.media_task_refs(c.id);
  if not(a.storage_path=any(refs)) then refs:=array_append(refs,a.storage_path); end if;
  perform private.media_write_task_refs(c,refs);
 end if;
 return private.media_asset_document(a);
end $function$
