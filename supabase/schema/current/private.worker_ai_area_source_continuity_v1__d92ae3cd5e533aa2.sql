CREATE OR REPLACE FUNCTION private.worker_ai_area_source_continuity_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_conversation_id uuid;
  v_areas jsonb;
begin
  select r.conversation_id,r.envelope#>'{profile,workAreas}'
    into v_conversation_id,v_areas
  from private.worker_ai_reviews r
  where r.id=new.review_id and r.account_id=new.account_id;
  if not found then raise exception 'WORKER_AI_SAVE_REVIEW_MISSING' using errcode='23503'; end if;
  v_areas:=coalesce(v_areas,'[]'::jsonb);
  update private.worker_ai_sessions s
     set base_hash=private.worker_ai_source_hash(new.account_id)
   where s.conversation_id=v_conversation_id and s.account_id=new.account_id
     and coalesce(s.candidate->'workAreas','[]'::jsonb)=v_areas;
  if not found then raise exception 'WORKER_AI_SAVED_AREA_SOURCE_MISMATCH' using errcode='PT409'; end if;
  return new;
end $function$
