CREATE OR REPLACE FUNCTION private.support_reference_v5(a uuid, v jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare k text;i uuid;rev integer;n public.needs;ag public.agreements;m public.agreement_messages;gm private.group_messages_v5;
 review private.ai_task_reviews;sr private.safety_reports;content jsonb;facts jsonb;resolution jsonb;paths jsonb;media jsonb;media_owner uuid;begin
 if jsonb_typeof(v) is distinct from 'object' or v-array['kind','id','revision']<>'{}' or not(v?&array['kind','id','revision'])
 or jsonb_typeof(v->'kind') is distinct from 'string' or jsonb_typeof(v->'id') is distinct from 'string'
 or coalesce(v->>'id','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 or (v->'revision'<>'null' and (jsonb_typeof(v->'revision')<>'number' or (v->>'revision')!~'^[1-9][0-9]{0,9}$')) then raise exception 'SUPPORT_REFERENCE_INVALID' using errcode='22023';end if;
 k:=v->>'kind';i:=(v->>'id')::uuid;rev:=(v->>'revision')::integer;
 perform private.closure_support_source_fence_v5(a,k,i);
 if k='TASK' then
  select * into n from public.needs where id=i for share;
  if not found or not(n.requester_account_id=a or n.status in('PUBLISHED','SELECTION') or rls_private.need_participant_can_read(n.id)) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  if n.revision is distinct from rev then raise exception 'SUPPORT_REFERENCE_STALE' using errcode='PT409';end if;
  content:=jsonb_build_object('title',n.title,'description',n.description,'status',n.status,'createdAt',n.created_at,'executionMode',n.execution_location_mode,'countryCode',n.task_country_code,'submitterRole',case when n.requester_account_id=a then 'REQUESTER' else 'READER' end);
  media_owner:=n.requester_account_id;paths:=to_jsonb(n.public_photo_paths);
 elsif k='AGREEMENT' then
  select * into ag from public.agreements where id=i for share;
  if not found or a not in(ag.requester_account_id,ag.worker_account_id) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  if ag.current_version is distinct from rev then raise exception 'SUPPORT_REFERENCE_STALE' using errcode='PT409';end if;
  content:=jsonb_build_object('needId',ag.need_id,'status',ag.status,'createdAt',ag.created_at,'submitterRole',case when a=ag.requester_account_id then 'REQUESTER' else 'WORKER' end);
 elsif k='AGREEMENT_MESSAGE' then
  select * into m from public.agreement_messages where id=i;
  select * into ag from public.agreements where id=m.agreement_id;
  if ag.id is null or a not in(ag.requester_account_id,ag.worker_account_id) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  if m.agreement_version is distinct from rev then raise exception 'SUPPORT_REFERENCE_STALE' using errcode='PT409';end if;
  -- Bilateral historical reads remain available to the two participants. A
  -- selected message never imports adjacent messages or private Agreement terms.
  content:=jsonb_build_object('agreementId',m.agreement_id,'body',case when m.voice_asset_id is not null then 'Glasovna poruka (zvuk nije deo prijave).' else m.body end,'createdAt',m.created_at,'mine',m.sender_account_id=a);
  if cardinality(m.photo_asset_ids)>0 then
   if exists(select 1 from unnest(m.photo_asset_ids)x left join private.agreement_photo_uploads_v5 p on p.id=x where p.id is null or p.attached_message_id is distinct from m.id or p.state<>'READY') then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   content:=content||jsonb_build_object('media',(select jsonb_agg(jsonb_build_object('assetId',p.id,'sha256',p.sanitized_sha256,'width',p.width,'height',p.height) order by ord)
    from unnest(m.photo_asset_ids) with ordinality x(id,ord) join private.agreement_photo_uploads_v5 p on p.id=x.id));
  end if;
 elsif k='GROUP_MESSAGE' then
  select * into gm from private.group_messages_v5 where id=i;
  if not found or rev is not null or not exists(select 1 from private.group_message_visibility_v5 where message_id=i and account_id=a)
  or not exists(select 1 from private.group_conversations_v5 g where g.id=gm.group_id and private.group_member_v5(g,a)) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  content:=jsonb_build_object('groupId',gm.group_id,'sequence',gm.sequence::text,'body',gm.body,'createdAt',gm.created_at,'mine',gm.sender_account_id=a);
 elsif k='TASK_REVIEW' then
  select * into review from private.ai_task_reviews where id=i and account_id=a;
  if not found or rev is not null then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  select coalesce(jsonb_agg(x),'[]') into facts from jsonb_array_elements(review.envelope->'publicProjection') x where x->>'key' not in('need.exact_address','need.access_notes','need.resolved_location','need.public_photo_paths');
  content:=jsonb_build_object('draftId',review.envelope->'draftId','draftRevision',review.envelope->'draftRevision','displayedContentDigest',review.envelope->'displayedContentDigest',
   'publicFacts',private.data_export_task_facts_v5(facts),'safety',review.envelope->'safety','createdAt',review.created_at,
   'policy',jsonb_build_object('bundleId',review.policy_binding->'bundleId','version',review.policy_binding->'version','contentSha256',review.policy_binding->'contentSha256'),
   'evaluation',(select jsonb_build_object('kind',c.evaluation->'kind','outcome',c.evaluation#>'{decision,outcome}','safeReasonCodes',c.evaluation#>'{decision,safeReasonCodes}') from private.ai_task_review_commands c where c.review_id=i));
  media_owner:=a;select x->'value' into paths from jsonb_array_elements(review.envelope->'publicProjection') x where x->>'key'='need.public_photo_paths';paths:=coalesce(paths,'[]');
 elsif k='SAFETY_REPORT' then
  select * into sr from private.safety_reports where id=i and reporter_account_id=a;
  if not found or rev is not null then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  -- Narrative remains solely in safety_reports; only its exact owned reference.
  content:=jsonb_build_object('category',sr.category,'needId',sr.need_id,'agreementId',sr.agreement_id,'createdAt',sr.created_at);
 else raise exception 'SUPPORT_REFERENCE_INVALID' using errcode='22023';end if;
 if media_owner is not null then
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(media_owner));
  resolution:=private.resolve_media_snapshot_v5(media_owner,coalesce(paths,'[]'));
  if resolution->'resolved' is distinct from 'true'::jsonb then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
  select coalesce(jsonb_agg(jsonb_build_object('assetId',x->'assetId','sha256',x->'sha256','width',x->'width','height',x->'height') order by x->>'assetId'),'[]') into media from jsonb_array_elements(resolution->'assets') x;
  content:=content||jsonb_build_object('media',media);
 end if;
 return jsonb_build_object('kind',k,'id',i,'revision',rev,'content',content);
end $function$
