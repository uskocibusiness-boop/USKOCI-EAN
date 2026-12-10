CREATE OR REPLACE FUNCTION private.media_write_task_refs(c ai_conversations, refs text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare old_fact public.ai_structured_facts; fid uuid:=extensions.gen_random_uuid();
begin
 if not private.media_refs_ready(c.account_id,refs) then raise exception 'PUBLIC_MEDIA_NOT_READY' using errcode='22023'; end if;
 select * into old_fact from public.ai_structured_facts where conversation_id=c.id and fact_key='need.public_photo_paths' and superseded_at is null for update;
 if found and old_fact.fact_value=to_jsonb(refs) then return; end if;
 if old_fact.id is not null then update public.ai_structured_facts set superseded_at=clock_timestamp() where id=old_fact.id; end if;
 insert into public.ai_structured_facts(id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
  confidence,fact_schema_version,value_type,display_value)
 values(fid,c.account_id,c.id,c.bound_need_id,'need.public_photo_paths',to_jsonb(refs),'NEEDS_CONFIRMATION','EXPLICIT_USER_ANSWER','NEED_DRAFT',1,
  'NEED_FACT_V2','TEXT_ARRAY',case when cardinality(refs)=0 then 'Bez fotografija' else cardinality(refs)::text||' fotografija' end);
 if old_fact.id is not null then update public.ai_structured_facts set superseded_by=fid where id=old_fact.id; end if;
 update public.ai_conversations set status='OPEN' where id=c.id;
end $function$
