-- Actual insertion time prevents a new retained hint sorting before an older one in a transaction.
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_store_classification_turn_hint_service(p_conversation_id uuid, p_draft_revision bigint, p_service text, p_mode text, p_ambiguity_prompt text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_current bigint; v_owner uuid; v_held boolean; v_existing private.classification_turn_hints;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then
  raise exception 'TAXONOMY_HINT_DENIED' using errcode='42501'; end if;
 if p_conversation_id is null or p_draft_revision is null or p_draft_revision<0
  or p_service is null or char_length(btrim(p_service)) not between 1 and 200
  or p_mode is not null and p_mode not in('ON_SITE','REMOTE')
  or p_ambiguity_prompt is null or char_length(btrim(p_ambiguity_prompt)) not between 8 and 600
  or p_reason is not null and char_length(p_reason)>300
 then raise exception 'TAXONOMY_HINT_INVALID' using errcode='22023'; end if;
 if not private.classification_hint_owner_open_v1(p_conversation_id) then return jsonb_build_object('stored',false,'reason','CONVERSATION_NOT_OPEN');end if;
 select account_id into v_owner from public.ai_conversations where id=p_conversation_id;
 if v_owner is null then return jsonb_build_object('stored',false,'reason','CONVERSATION_NOT_OPEN');end if;
 -- Owner closure lock is already held. Serialize with retention-hold writers before conversation locks.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||v_owner::text,0));
 perform pg_advisory_xact_lock(hashtextextended('classification-hint:'||p_conversation_id::text,0));
 v_current:=private.classification_conversation_revision_v1(p_conversation_id);
 if v_current is null then return jsonb_build_object('stored',false,'reason','CONVERSATION_NOT_OPEN'); end if;
 if v_current<>p_draft_revision then return jsonb_build_object('stored',false,'reason','STALE_REVISION','currentRevision',v_current); end if;
 select exists(select 1 from private.retention_holds h where h.account_id=v_owner and h.active and (h.conversation_id is null or h.conversation_id=p_conversation_id)) into v_held;
 -- Preserve held content. The existing one-day read window remains independent of evidence retention.
 if v_held then
  select * into v_existing from private.classification_turn_hints
   where conversation_id=p_conversation_id and draft_revision=p_draft_revision and consumed_at is null and created_at>clock_timestamp()-interval '1 day'
   order by created_at desc,id desc limit 1;
  if found and v_existing.service is not distinct from btrim(p_service)
   and v_existing.mode is not distinct from p_mode
   and v_existing.ambiguity_prompt is not distinct from btrim(p_ambiguity_prompt)
   and v_existing.reason is not distinct from nullif(btrim(p_reason),'') then
   return jsonb_build_object('stored',true,'draftRevision',p_draft_revision);
  end if;
 else
  -- No cross-account cleanup on a user request. Keep existing seven-day TTL, bounded to this conversation.
  delete from private.classification_turn_hints h where h.id in(
   select t.id from private.classification_turn_hints t where t.conversation_id=p_conversation_id and t.created_at<clock_timestamp()-interval '7 days'
   order by t.created_at,t.id limit 100);
  delete from private.classification_turn_hints
   where conversation_id=p_conversation_id and consumed_at is null and draft_revision=p_draft_revision;
 end if;
 insert into private.classification_turn_hints(conversation_id,draft_revision,service,mode,ambiguity_prompt,reason,created_at)
 values(p_conversation_id,p_draft_revision,btrim(p_service),p_mode,btrim(p_ambiguity_prompt),nullif(btrim(p_reason),''),clock_timestamp());
 return jsonb_build_object('stored',true,'draftRevision',p_draft_revision);
end $function$;
