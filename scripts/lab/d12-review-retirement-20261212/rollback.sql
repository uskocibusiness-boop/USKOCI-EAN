-- Exact R08 live preimage restoration for the confirmed LAB, with R10 invariance.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
CREATE TEMP TABLE d12_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() AS source_digest,
       private.closure_erasure_program_digest_v5() AS erasure_digest,
       private.closure_schema_digest_v5_139() AS schema_digest;
DO $preflight$ BEGIN
 IF to_regprocedure('public.rpc_get_my_agreement_review(uuid)') IS NOT NULL
   OR to_regprocedure('public.rpc_submit_agreement_review(uuid,uuid,jsonb,jsonb,uuid)') IS NOT NULL
 THEN RAISE EXCEPTION 'D12_ROLLBACK_LEGACY_ALREADY_PRESENT'; END IF;
 IF (SELECT count(*) FROM pg_proc p WHERE p.oid IN (
       'public.rpc_get_my_agreement_review_v2(uuid)'::regprocedure,
       'public.rpc_submit_agreement_review_v2(uuid,uuid,jsonb,jsonb,uuid,jsonb)'::regprocedure)
     AND ((p.proname='rpc_get_my_agreement_review_v2' AND md5(p.prosrc)='c506ccaee6d97781a25d4a70dc333157')
       OR (p.proname='rpc_submit_agreement_review_v2' AND md5(p.prosrc)='4dae51d1a5b14b9d76c4431495c138d1'))) <> 2
 THEN RAISE EXCEPTION 'D12_ROLLBACK_V2_DRIFT'; END IF;
END $preflight$;
CREATE FUNCTION public.rpc_get_my_agreement_review(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); a public.agreements; r private.agreement_reviews; own_review jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id);
 if not found then raise exception 'REVIEW_NOT_ALLOWED' using errcode='42501'; end if;
 select * into r from private.agreement_reviews where agreement_id=a.id and reviewer_account_id=u;
 own_review:=case when found then private.review_receipt(r,false) else null end;
 return jsonb_build_object('accountId',u,'agreementId',a.id,
 'targetAccountId',case when u=a.requester_account_id then a.worker_account_id else a.requester_account_id end,
 'eligible',coalesce(own_review is null and not private.closure_account_restricted(u)
   and statement_timestamp()<private.agreement_review_deadline_v1(a.id),false),
 'review',own_review,'tagCatalog',jsonb_build_object('version','PRE_V3_REVIEW_TAGS_V1','maxTags',3,'tags',to_jsonb(private.review_tag_catalog())),
 'authoritative',true);
end;
$function$;

CREATE FUNCTION public.rpc_submit_agreement_review(p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); a public.agreements; r private.agreement_reviews;
 rating_value numeric; tags_value text[]; h text; target_role text; review_deadline timestamptz;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_agreement_id is null or p_target_account_id is null or p_target_account_id=u or p_client_request_id is null
 or jsonb_typeof(p_rating) is distinct from 'number' or length(p_rating::text)>30 then
  raise exception 'REVIEW_INPUT_INVALID' using errcode='22023';
 end if;
 rating_value:=(p_rating#>>'{}')::numeric;
 if rating_value not between 1 and 5 or trunc(rating_value)<>rating_value then
  raise exception 'REVIEW_INPUT_INVALID' using errcode='22023';
 end if;
 if jsonb_typeof(p_tags) is distinct from 'array' then raise exception 'REVIEW_TAGS_INVALID' using errcode='22023'; end if;
 if jsonb_array_length(p_tags)>3 or exists(select 1 from jsonb_array_elements(p_tags) t
  where jsonb_typeof(t.value)<>'string' or not (t.value#>>'{}'=any(private.review_tag_catalog()))) then
  raise exception 'REVIEW_TAGS_INVALID' using errcode='22023';
 end if;
 tags_value:=array(select t.value#>>'{}' from jsonb_array_elements(p_tags) t order by (t.value#>>'{}') collate "C");
 if not private.review_tags_valid(tags_value) then raise exception 'REVIEW_TAGS_INVALID' using errcode='22023'; end if;
 h:=encode(extensions.digest(jsonb_build_object('agreementId',p_agreement_id,'target',p_target_account_id,
  'rating',rating_value::integer,'tags',to_jsonb(tags_value))::text,'sha256'),'hex');
 -- Same successful command remains an immutable read, even after a later block.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:review-command:'||u::text||':'||p_client_request_id::text,9120));
 select * into r from private.agreement_reviews where reviewer_account_id=u and client_request_id=p_client_request_id;
 if found then
  if r.input_hash<>h then raise exception 'REQUEST_ID_REUSED' using errcode='22023'; end if;
  return private.review_receipt(r,true);
 end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id) for share;
 if not found then raise exception 'REVIEW_NOT_ALLOWED' using errcode='42501'; end if;
 if p_target_account_id<>(case when u=a.requester_account_id then a.worker_account_id else a.requester_account_id end) then
  raise exception 'REVIEW_NOT_ALLOWED' using errcode='42501';
 end if;
 -- A successful immutable request replay above remains readable after expiry.
 -- New reviews require the actual current-version completion timestamp.
 review_deadline:=private.agreement_review_deadline_v1(a.id);
 if review_deadline is null then
  raise exception 'REVIEW_NOT_COMPLETED' using errcode='55000';
 end if;
 if statement_timestamp()>=review_deadline then
  raise exception 'REVIEW_WINDOW_CLOSED' using errcode='55000';
 end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:review-agreement:'||a.id::text||':'||u::text,9120));
 if exists(select 1 from private.agreement_reviews where agreement_id=a.id and reviewer_account_id=u) then
  raise exception 'REVIEW_ALREADY_SUBMITTED' using errcode='55000';
 end if;
 -- A block cannot remove the counterpart's completed-work review entitlement.
 -- P8 suppresses ordinary deliveries, including this event, for blocked pairs.
 insert into private.agreement_reviews(agreement_id,reviewer_account_id,target_account_id,rating,tags,client_request_id,input_hash)
 values(a.id,u,p_target_account_id,rating_value::integer,tags_value,p_client_request_id,h) returning * into r;
 perform private.audit_marketplace(u,'AGREEMENT_REVIEW_SUBMITTED','AGREEMENT',a.id,a.current_version,jsonb_build_object('reviewId',r.id));
 target_role:=case when u=a.requester_account_id then 'WORKER' else 'REQUESTER' end;
 perform private.emit_event(p_target_account_id,target_role,'REVIEW_RECEIVED','AGREEMENT',a.id,a.current_version,
  'Nova ocena','Dobili ste ocenu za završen Dogovor.','agreement-review:'||r.id::text,'NORMAL','{}'::jsonb,null);
 return private.review_receipt(r,false);
end;
$function$;
REVOKE ALL ON FUNCTION public.rpc_get_my_agreement_review(uuid),
  public.rpc_submit_agreement_review(uuid,uuid,jsonb,jsonb,uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.rpc_get_my_agreement_review(uuid),
  public.rpc_submit_agreement_review(uuid,uuid,jsonb,jsonb,uuid)
  TO authenticated, service_role;
DO $postflight$ BEGIN
 IF (SELECT count(*) FROM pg_proc p WHERE p.oid IN (
       'public.rpc_get_my_agreement_review(uuid)'::regprocedure,
       'public.rpc_submit_agreement_review(uuid,uuid,jsonb,jsonb,uuid)'::regprocedure)
     AND pg_get_userbyid(p.proowner)='postgres'
     AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
     AND ((p.proname='rpc_get_my_agreement_review' AND md5(p.prosrc)='50ac52d8051ab4bed9c8cc212e6b0eac')
       OR (p.proname='rpc_submit_agreement_review' AND md5(p.prosrc)='e33d97a04f2948175a74148cd8c525af'))) <> 2
   OR private.closure_source_digest_v5() IS DISTINCT FROM (SELECT source_digest FROM pg_temp.d12_r10_before)
   OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM (SELECT erasure_digest FROM pg_temp.d12_r10_before)
   OR private.closure_schema_digest_v5_139() IS DISTINCT FROM (SELECT schema_digest FROM pg_temp.d12_r10_before)
 THEN RAISE EXCEPTION 'D12_ROLLBACK_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
NOTIFY pgrst, 'reload schema';
COMMIT;
