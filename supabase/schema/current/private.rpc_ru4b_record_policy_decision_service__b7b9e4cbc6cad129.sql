CREATE OR REPLACE FUNCTION private.rpc_ru4b_record_policy_decision_service(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text, p_policy_bundle_id uuid, p_outcome text, p_safe_reason_codes text[], p_decision_source text, p_service_provenance jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_bundle private.publication_policy_bundles%rowtype;
  v_rules text[];
  v_identity text;
  v_id uuid;
begin
  if p_subject_kind not in ('QUESTION','ANSWER') then raise exception 'RU4B_POLICY_SUBJECT_INVALID' using errcode='P0001'; end if;
  if p_outcome not in ('ALLOW','CLARIFY','REVIEW','BLOCK') then raise exception 'RU4B_POLICY_OUTCOME_INVALID' using errcode='P0001'; end if;
  
 if p_outcome='ALLOW' and not exists(select 1 from private.qa_ai_commands c join private.publication_policy_bundles b on b.id=c.policy_bundle_id
  where c.id::text=p_service_provenance->>'classificationId' and c.state='PROCESSING' and c.provider_dispatched
   and p_decision_source='GEMINI_QA_V5' and c.need_id=p_need_id and c.need_revision=p_need_revision
   and c.question_id is not distinct from p_question_id and c.content_fingerprint=p_content_fingerprint
   and c.policy_bundle_id=p_policy_bundle_id and b.policy_id='PRESELECTION_QA_V1'
   and c.source_hash=p_service_provenance->>'sourceHash' and c.policy_hash=p_service_provenance->>'policyHash')
 then raise exception 'RU4B_ALLOW_NOT_ENABLED' using errcode='P0001';end if;
 
  select * into v_bundle from private.publication_policy_bundles where id=p_policy_bundle_id;
  if not found or not v_bundle.is_reviewed or not v_bundle.is_complete or not v_bundle.is_active then
    raise exception 'RU4B_POLICY_BUNDLE_NOT_READY' using errcode='P0001';
  end if;
  if v_bundle.effective_from is not null and v_bundle.effective_from > statement_timestamp() then raise exception 'RU4B_POLICY_BUNDLE_NOT_CURRENT' using errcode='P0001'; end if;
  if v_bundle.effective_until is not null and v_bundle.effective_until <= statement_timestamp() then raise exception 'RU4B_POLICY_BUNDLE_NOT_CURRENT' using errcode='P0001'; end if;
  select array_agg(rule_id order by rule_id) into v_rules from private.publication_policy_rule_refs where bundle_id=v_bundle.id;
  if coalesce(cardinality(v_rules),0)=0 then raise exception 'RU4B_POLICY_RULES_MISSING' using errcode='P0001'; end if;
  v_identity:=encode(extensions.digest(convert_to(jsonb_build_object(
    'subjectKind',p_subject_kind,'needId',p_need_id,'needRevision',p_need_revision,
    'questionId',p_question_id,'contentFingerprint',p_content_fingerprint,
    'policyBundleId',p_policy_bundle_id,'outcome',p_outcome,'source',p_decision_source
  )::text,'UTF8'),'sha256'),'hex');
  select id into v_id from private.preselection_qa_policy_decisions where decision_identity=v_identity;
  if found then return v_id; end if;
  insert into private.preselection_qa_policy_decisions(
    subject_kind,need_id,need_revision,question_id,content_fingerprint,
    policy_bundle_id,policy_id,policy_version,jurisdiction,rule_ids,rule_provenance_snapshot,
    outcome,safe_reason_codes,decision_source,service_provenance,decision_identity
  ) values (
    p_subject_kind,p_need_id,p_need_revision,p_question_id,p_content_fingerprint,
    v_bundle.id,v_bundle.policy_id,v_bundle.version,v_bundle.jurisdiction,v_rules,
    (select jsonb_agg(jsonb_build_object('ruleId',r.rule_id,'provenance',r.rule_provenance) order by r.rule_id) from private.publication_policy_rule_refs r where r.bundle_id=v_bundle.id),
    p_outcome,coalesce(p_safe_reason_codes,'{}'::text[]),p_decision_source,coalesce(p_service_provenance,'{}'::jsonb),v_identity
  ) returning id into v_id;
  return v_id;
end;
$function$
