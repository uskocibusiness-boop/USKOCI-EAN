-- UI-010: one confirmed name command updates both owned profile roles atomically.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE one_name_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() source_digest,
 private.closure_erasure_program_digest_v5() erasure_digest,
 private.closure_schema_digest_v5_139() schema_digest;
DO $preflight$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_requester_profile(text,jsonb,uuid)'))
    IS DISTINCT FROM 'cb27877dbf468bf23ef08ea65b6be1b7'
 THEN RAISE EXCEPTION 'ONE_NAME_PREFLIGHT_FAILED'; END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION public.rpc_save_requester_profile(p_expected_revision text, p_display_name jsonb, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles; previous_token text; wanted text; supplied text; h text; old_receipt private.requester_identity_commands; doc jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_client_request_id is null or p_expected_revision is null or p_expected_revision !~ '^[0-9a-f]{64}$'
   or jsonb_typeof(p_display_name) is distinct from 'string' then
   raise exception 'REQUESTER_PROFILE_INPUT_INVALID' using errcode='22023'; end if;
 supplied:=p_display_name#>>'{}';
 if octet_length(supplied)>800 or length(btrim(supplied)) not between 1 and 200 or supplied ~ '[[:cntrl:]]' then
   raise exception 'REQUESTER_PROFILE_INPUT_INVALID' using errcode='22023'; end if;
 wanted:=btrim(supplied);
 h:=encode(extensions.digest(jsonb_build_object('revision',p_expected_revision,'displayName',wanted)::text,'sha256'),'hex');
 select * into p from public.app_profiles where account_id=auth.uid() and kind='REQUESTER' for update;
 if not found then raise exception 'REQUESTER_PROFILE_REQUIRED' using errcode='55000'; end if;
 if p.profile_status not in('ACTIVE','DRAFT') then raise exception 'REQUESTER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 select * into old_receipt from private.requester_identity_commands where account_id=auth.uid() and client_request_id=p_client_request_id;
 if found then
   if old_receipt.input_hash<>h or old_receipt.profile_id<>p.id then raise exception 'REQUEST_ID_REUSED' using errcode='22023'; end if;
   return old_receipt.receipt||jsonb_build_object('idempotentReplay',true);
 end if;
 doc:=private.requester_identity_document(p.id);
 if doc->>'revision'<>p_expected_revision then raise exception 'REQUESTER_PROFILE_STALE' using errcode='PT409'; end if;
 if p.display_name is distinct from wanted then
   previous_token:=current_setting('uskoci.profile_mutation',true);
   perform set_config('uskoci.profile_mutation','REQUESTER_IDENTITY',true);
   update public.app_profiles set display_name=wanted where id=p.id;
   perform set_config('uskoci.profile_mutation',coalesce(previous_token,''),true);
 end if;
 -- The optional WORKER row is changed in this same transaction. A failed
 -- second update rolls back the first update and its idempotency receipt.
 update public.app_profiles set display_name=wanted
   where account_id=auth.uid() and kind='WORKER' and display_name is distinct from wanted;
 doc:=jsonb_build_object('saved',true,'idempotentReplay',false,'clientRequestId',p_client_request_id,
   'identity',private.requester_identity_document(p.id));
 insert into private.requester_identity_commands(account_id,client_request_id,profile_id,input_hash,receipt)
   values(auth.uid(),p_client_request_id,p.id,h,doc);
 return doc;
end;
$function$;
DO $postflight$
BEGIN
 IF EXISTS(SELECT 1 FROM one_name_r10_before b WHERE b.source_digest IS DISTINCT FROM private.closure_source_digest_v5()
   OR b.erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
   OR b.schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139())
 THEN RAISE EXCEPTION 'ONE_NAME_R10_CHANGED'; END IF;
END $postflight$;
COMMIT;
SELECT jsonb_build_object('status','PROFILE_ONE_NAME_PASS',
 'bodyMd5',(SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_save_requester_profile(text,jsonb,uuid)'::regprocedure),
 'workerSync',(SELECT position('kind=''WORKER''' in prosrc)>0 FROM pg_proc
    WHERE oid='public.rpc_save_requester_profile(text,jsonb,uuid)'::regprocedure));
