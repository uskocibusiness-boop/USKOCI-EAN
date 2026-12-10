CREATE OR REPLACE FUNCTION private.ru4b_has_exact_policy_allow(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists(
    select 1
    from private.preselection_qa_policy_decisions d
    join private.publication_policy_bundles b on b.id=d.policy_bundle_id
    where d.subject_kind=p_subject_kind
      and d.need_id=p_need_id
      and d.need_revision=p_need_revision
      and d.question_id is not distinct from p_question_id
      and d.content_fingerprint=p_content_fingerprint
      and d.outcome='ALLOW'
 and (d.decision_source<>'GEMINI_QA_V5' or exists(select 1 from private.qa_ai_commands c where c.policy_decision_id=d.id and c.state in('READY','COMMITTED')
  and c.source_hash=(private.qa_ai_source(c.need_id,c.need_revision,c.question_id)->>'sourceHash')))
 
      and b.policy_id=d.policy_id
      and b.version=d.policy_version
      and b.jurisdiction=d.jurisdiction
      and b.is_reviewed=true
      and b.is_complete=true
      and b.is_active=true
      and (b.effective_from is null or b.effective_from <= statement_timestamp())
      and (b.effective_until is null or b.effective_until > statement_timestamp())
      and not exists(
        select 1 from unnest(d.rule_ids) rid
        where not exists(
          select 1 from private.publication_policy_rule_refs r
          where r.bundle_id=b.id and r.rule_id=rid
        )
      )
  )
$function$
