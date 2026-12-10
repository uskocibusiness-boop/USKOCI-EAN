CREATE OR REPLACE FUNCTION public.rpc_taxonomy_get_unconsumed_turn_hint_service(p_conversation_id uuid, p_draft_revision bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_row private.classification_turn_hints%rowtype;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception 'TAXONOMY_HINT_DENIED' using errcode='42501'; end if;
 if p_conversation_id is null or p_draft_revision is null or p_draft_revision<0 then
  raise exception 'TAXONOMY_HINT_INVALID' using errcode='22023'; end if;
 if not private.classification_hint_owner_open_v1(p_conversation_id) then return null;end if;
 if private.classification_conversation_revision_v1(p_conversation_id) is distinct from p_draft_revision then return null; end if;
 select * into v_row from private.classification_turn_hints
  where conversation_id=p_conversation_id and draft_revision=p_draft_revision
    and consumed_at is null and created_at>clock_timestamp()-interval '1 day'
  order by created_at desc,id desc limit 1;
 if not found then return null; end if;
 return jsonb_build_object('conversationId',v_row.conversation_id,'draftRevision',v_row.draft_revision,
  'service',v_row.service,'mode',v_row.mode,'ambiguityPrompt',v_row.ambiguity_prompt,'reason',v_row.reason);
end $function$
