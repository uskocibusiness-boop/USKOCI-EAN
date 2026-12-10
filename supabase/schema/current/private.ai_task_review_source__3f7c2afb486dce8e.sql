CREATE OR REPLACE FUNCTION private.ai_task_review_source(cid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare d jsonb; aid uuid; refs text[];
begin
 d:=private.ai_task_review_source_before_media(cid); aid:=(d#>>'{conversation,accountId}')::uuid; refs:=private.media_task_refs(cid);
 if not private.media_refs_ready(aid,refs) or exists(select 1 from private.owned_media_assets where conversation_id=cid and selected and state in('PROCESSING','STAGED'))
 then raise exception 'PUBLIC_MEDIA_NOT_READY' using errcode='55000'; end if;
 return d||jsonb_build_object('media',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'ref',a.storage_path,'sha256',a.sanitized_sha256,
  'width',a.width,'height',a.height,'bytes',a.byte_size) order by a.storage_path) from private.owned_media_assets a where a.storage_path=any(refs)),'[]'::jsonb));
end $function$
