-- WI-12 / F-329 (AUTH, P1): unverified export artifact no longer blocks closure forever once cleanup confirmed deletion. APPLIED to DEV 2026-12-04 (migration wi12_unverified_export_settled_20261204, ledger 414→415, post md5 + ACL {postgres=X/postgres} verified).
-- Expected post md5 45721884afe82c86c8300048a3612e60. Rollback: rollback_wi12_unverified_export_settled_20261204.sql (exact preimage). No retention period changes.
DO $wi12_blockers_preflight$
BEGIN
  IF md5(pg_get_functiondef('private.closure_blockers_v5(uuid)'::regprocedure)) IS DISTINCT FROM 'a1e1bcf61d729f7a63e41cd50a207fae'
  THEN RAISE EXCEPTION 'WI12_BLOCKERS_PREIMAGE_DRIFT'; END IF;
END $wi12_blockers_preflight$;

CREATE OR REPLACE FUNCTION private.closure_blockers_v5(a uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare codes text[]:='{}';
begin
 if exists(select 1 from private.retention_holds where account_id=a and active) then codes:=array_append(codes,'RETENTION_HOLD');end if;
 if exists(select 1 from public.agreements where (requester_account_id=a or worker_account_id=a) and status not in('COMPLETED','CANCELLED')) then codes:=array_append(codes,'ACTIVE_AGREEMENT');end if;
 if exists(select 1 from public.needs where requester_account_id=a and status in('PUBLISHED','SELECTION','ACTIVE')) then codes:=array_append(codes,'OPEN_TASK');end if;
 if exists(select 1 from public.marketplace_responses where worker_account_id=a and status in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')) then codes:=array_append(codes,'ACTIVE_APPLICATION');end if;
 if exists(select 1 from private.ai_need_turn_commands where account_id=a and state='PROCESSING')
 or exists(select 1 from private.worker_ai_turns where account_id=a and state='PROCESSING')
 or exists(select 1 from private.ai_task_review_pre_evaluations where account_id=a and state='EVALUATING' and lease_expires_at>statement_timestamp())
 or exists(select 1 from private.qa_ai_commands where account_id=a and state='PROCESSING')
 or exists(select 1 from private.retention_jobs where account_id=a and status='CLAIMED')
 or exists(select 1 from public.data_export_requests where account_id=a and status='PROCESSING') then codes:=array_append(codes,'PENDING_WORKFLOW');end if;
 if exists(select 1 from private.owned_media_assets where account_id=a and dispatch_state='DISPATCHING')
 -- WI-12 / F-329: an unverified export artifact is settled once its producer lease is over, no cleanup is in flight and
 -- cleanup confirmed the object deleted. Before, such an artifact blocked closure forever. A late upload of that exact path
 -- still lands in data-export-artifacts under the owner prefix and is removed by the closure storage inventory.
 or exists(select 1 from private.data_export_artifacts where account_id=a and verified_at is null
  and not (deleted_at is not null and cleanup_deleted is true and cleanup_lease_until is null and lease_until<=statement_timestamp()))
  then codes:=array_append(codes,'STORAGE_PRODUCER_UNSETTLED');end if;
 -- A foreign bucket or a legacy object without an authoritative owner-prefix
 -- cannot become an arbitrary service-role deletion target.
 if exists(select 1 from storage.objects where (owner_id=a::text or split_part(name,'/',1)=a::text)
 and (bucket_id not in('profile-media','data-export-artifacts','agreement-voice') or split_part(name,'/',1)<>a::text or name~'(^|/)[.][.](/|$)' or strpos(name,chr(92))>0)) then codes:=array_append(codes,'STORAGE_INVENTORY_UNSUPPORTED');end if;
 if private.media_owner_protected_v5(a) then codes:=array_append(codes,'MEDIA_EVIDENCE_POLICY_NOT_READY');end if;
 if exists(select 1 from private.support_cases_v5 where account_id=a) then codes:=array_append(codes,'SUPPORT_RETENTION_POLICY_NOT_READY');end if;
 if exists(select 1 from private.agreement_photo_uploads_v5 where account_id=a and dispatch_state='DISPATCHING')
 or exists(select 1 from private.agreement_voice_uploads_v1 where account_id=a and dispatch_state='DISPATCHING') then codes:=array_append(codes,'MEDIA_UPLOAD_PENDING');end if;
 return codes;
end $function$;
