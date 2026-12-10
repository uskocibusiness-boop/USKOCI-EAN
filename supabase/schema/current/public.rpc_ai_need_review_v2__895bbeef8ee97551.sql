CREATE OR REPLACE FUNCTION public.rpc_ai_need_review_v2(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_conv public.ai_conversations%rowtype;
  v_facts jsonb;
  v_missing jsonb;
  v_safety text;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;

  select * into v_conv
    from public.ai_conversations
   where id=p_conversation_id
   for share;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if v_conv.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  if v_conv.purpose<>'NEED_INTAKE' then raise exception 'CONVERSATION_PURPOSE_MISMATCH' using errcode='P0001'; end if;

  -- Ignore null/unsupported rows so they cannot clear an earlier BLOCK.
  -- No supported decision retains the existing conservative REVIEW fallback.
  select coalesce((
    select m.safety from public.ai_messages m
     where m.conversation_id=p_conversation_id
       and m.role='ASSISTANT'
       and m.safety in ('ALLOW','CLARIFY','REVIEW','BLOCK')
     order by m.sequence_no desc
     limit 1
  ),'REVIEW') into v_safety;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id',f.id,
      'key',f.fact_key,
      'value',f.fact_value,
      'displayValue',coalesce(f.display_value,
        case when jsonb_typeof(f.fact_value)='string' then f.fact_value#>>'{}' else f.fact_value::text end),
      'status',f.status,
      'source',f.source,
      'evidence',f.evidence_excerpt,
      'schemaVersion',f.fact_schema_version,
      'valueType',f.value_type,
      'privacyClass',coalesce(r.privacy_class,'PRIVATE'),
      'requiredForDraft',coalesce(r.required_for_draft,false),
      'material',coalesce(r.material,true)
    ) order by f.created_at,f.fact_key
  ),'[]'::jsonb)
    into v_facts
    from public.ai_structured_facts f
    left join private.need_fact_registry r
      on r.fact_key=f.fact_key and f.fact_schema_version='NEED_FACT_V2'
   where f.conversation_id=p_conversation_id
     and f.superseded_at is null;

  if v_conv.fact_schema_version='NEED_FACT_V2' then
    select coalesce(jsonb_agg(r.fact_key order by r.fact_key),'[]'::jsonb)
      into v_missing
      from private.need_fact_registry r
     where r.required_for_draft
       and not exists (
         select 1 from public.ai_structured_facts f
          where f.conversation_id=p_conversation_id
            and f.fact_key=r.fact_key
            and f.fact_schema_version='NEED_FACT_V2'
            and f.status='CONFIRMED'
            and f.superseded_at is null
       );
  else
    v_missing:='[]'::jsonb;
  end if;

  return jsonb_build_object(
    'conversationId',v_conv.id,
    'schemaVersion',v_conv.fact_schema_version,
    'status',v_conv.status,
    'boundNeedId',v_conv.bound_need_id,
    'facts',v_facts,
    'missingRequired',v_missing,
    'safety',v_safety,
    'canSaveDraft',
      v_conv.fact_schema_version='NEED_FACT_V2'
      and v_conv.status='OPEN'
      and jsonb_array_length(v_missing)=0
      and v_safety<>'BLOCK'
  );
end
$function$
