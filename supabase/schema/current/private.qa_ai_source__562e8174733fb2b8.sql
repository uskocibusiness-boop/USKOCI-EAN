CREATE OR REPLACE FUNCTION private.qa_ai_source(nid uuid, rev integer, qid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;q private.preselection_qa_questions;b private.publication_policy_bundles;task_bundle uuid;
 qa_policy jsonb;task_policy jsonb;answer_text text;answer_version integer;conditions text[];public_task jsonb;material jsonb;policy_hash text;
begin
 select * into n from public.needs where id=nid;
 if not found or n.revision<>rev or n.status not in('PUBLISHED','ACTIVE') then return null;end if;
 if qid is not null then
  select * into q from private.preselection_qa_questions where id=qid and need_id=nid and need_revision=rev;
  if not found or q.status in('IGNORED','REPORTED') then return null;end if;
  select a.answer_text,a.answer_version into answer_text,answer_version from private.preselection_qa_answer_versions a where a.question_id=q.id order by a.answer_version desc limit 1;
 end if;
 select * into b from private.publication_policy_bundles where id=private.current_publication_policy_bundle('PRESELECTION_QA_V1',n.task_country_code,statement_timestamp());
 if b.id is null then return null;end if;
 qa_policy:=private.publication_policy_document(b.id);
 task_bundle:=private.current_publication_policy_bundle('RS_PUBLICATION_POLICY_MINIMUM',n.task_country_code,statement_timestamp());
 task_policy:=private.publication_policy_document(task_bundle);
 if qa_policy is null or task_policy is null then return null;end if;
 policy_hash:=encode(extensions.digest(convert_to(jsonb_build_object('qa',qa_policy,'taskSafety',task_policy)::text,'UTF8'),'sha256'),'hex');
 select critical_conditions into conditions from public.need_requirement_details where need_id=n.id;
 public_task:=jsonb_build_object('title',n.title,'description',n.description,'category',n.category,'scheduleKind',n.schedule_kind,
  'startsAt',n.starts_at,'endsAt',n.ends_at,'requiredSlots',n.required_slots,'priceMode',n.mode,'requesterPriceRsd',n.requester_price_rsd,
  'requiredSkills',to_jsonb(coalesce(n.required_skills,'{}'::text[])),'requiredTools',to_jsonb(coalesce(n.required_tools,'{}'::text[])),
  'requiredVehicles',to_jsonb(coalesce(n.required_vehicles,'{}'::text[])),'requiredLicenses',to_jsonb(coalesce(n.required_licenses,'{}'::text[])),
  'minimumExperienceYears',n.minimum_experience_years,'verifiedIdentityRequired',coalesce(n.verified_identity_required,false),
  'criticalConditions',to_jsonb(coalesce(conditions,'{}'::text[])),
  'publicGeography',(private.need_publication_fingerprint_snapshot(n.id)->'publicGeography')-ARRAY['approximateLat','approximateLng']);
 material:=jsonb_build_object('needId',n.id,'revision',n.revision,'status',n.status,'marker',private.need_edit_base_marker(n.id),
  'question',case when qid is null then null else to_jsonb(q) end,'answerVersion',answer_version,'answerText',answer_text,
  'policyBundle',b.id,'taskPolicyBundle',task_bundle,'policyHash',policy_hash);
 return jsonb_build_object('sourceHash',encode(extensions.digest(convert_to(material::text,'UTF8'),'sha256'),'hex'),
  'policyBundleId',b.id,'policyHash',policy_hash,'policy',qa_policy,'taskSafetyPolicy',task_policy,'publicTask',public_task,
  'question',case when qid is null then null else jsonb_build_object('text',q.question_text,'answerText',answer_text,'answerVersion',answer_version) end);
end $function$
