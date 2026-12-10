CREATE OR REPLACE FUNCTION private.retention_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare i integer;j jsonb;r jsonb;deleted integer:=0;deferred integer:=0;
begin
 for i in 1..greatest(1,least(coalesce(p_batch,25),25)) loop
   j:=private.claim_retention_job();if j->>'kind'<>'CLAIMED' then
     return jsonb_build_object('deletedConversations',deleted,'deferred',deferred,'state',j->>'kind','code',j->>'code','storageCleanup','NOT_APPLICABLE');end if;
   r:=private.execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
   if r->>'status'='SUCCEEDED' then deleted:=deleted+1;else deferred:=deferred+1;end if;
 end loop;
 return jsonb_build_object('deletedConversations',deleted,'deferred',deferred,'state','BATCH_COMPLETED','storageCleanup','NOT_APPLICABLE');
end $function$
