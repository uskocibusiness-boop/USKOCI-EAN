CREATE OR REPLACE FUNCTION public.rpc_taxonomy_consume_turn_hint_revision_service(p_conversation_id uuid, p_draft_revision bigint, p_service text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_count integer;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception 'TAXONOMY_HINT_DENIED' using errcode='42501'; end if;
 if p_conversation_id is null or p_draft_revision is null or p_draft_revision<0 then
  raise exception 'TAXONOMY_HINT_INVALID' using errcode='22023'; end if;
 if not private.classification_hint_owner_open_v1(p_conversation_id) then return jsonb_build_object('consumed',0,'draftRevision',p_draft_revision);end if;
 update private.classification_turn_hints set consumed_at=clock_timestamp()
  where conversation_id=p_conversation_id and draft_revision=p_draft_revision and consumed_at is null
    and (p_service is null or service is not distinct from p_service);
 get diagnostics v_count=row_count;
 return jsonb_build_object('consumed',v_count,'draftRevision',p_draft_revision);
end $function$
