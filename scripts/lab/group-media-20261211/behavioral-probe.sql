-- Actual native PostgreSQL roles, session rows, constraints, triggers and current RPCs.
-- Claims and business fixtures are synthetic and rolled back. This is NOT a JWT,
-- binary Storage transfer, external Edge call or physical-device qualification.
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(id,email,created_at,raw_app_meta_data,raw_user_meta_data)
 SELECT ('00000000-0000-4000-8000-00000000bb0'||i)::uuid,'group-'||i||'@lab.uskoci.invalid',now(),
  '{"provider":"email","providers":["email"]}'::jsonb,jsonb_build_object('full_name','LAB Group '||i,'adult_self_attested_v1',true) FROM generate_series(1,5)i;
INSERT INTO auth.sessions(id,user_id,created_at,updated_at)
 SELECT ('00000000-0000-4000-8000-00000000bb1'||i)::uuid,('00000000-0000-4000-8000-00000000bb0'||i)::uuid,now(),now() FROM generate_series(1,5)i;
CREATE TEMP TABLE group_media_probe(name text PRIMARY KEY,doc jsonb NOT NULL);
GRANT SELECT,INSERT,UPDATE ON group_media_probe TO authenticated,service_role;
INSERT INTO public.needs(id,requester_account_id,requester_profile_id,status,title,description,category,required_slots,schedule_kind,mode,requester_price_rsd,price_basis,execution_location_mode)
 SELECT '00000000-0000-4000-8000-00000000bb20',account_id,id,'DRAFT','LAB grupni prilozi','Sintetički potvrđeni Dogovori za grupnu probu.','Tehničko crtanje',4,'REMOTE_ANYTIME','MY_PRICE',1000,'TOTAL','REMOTE'
 FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000bb01' AND kind='REQUESTER';
CREATE FUNCTION pg_temp.group_media_add_member(worker uuid,slots integer) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE req uuid:='00000000-0000-4000-8000-00000000bb01';n uuid:='00000000-0000-4000-8000-00000000bb20';
 req_profile uuid;worker_profile uuid;response uuid:=gen_random_uuid();selection uuid:=gen_random_uuid();ag uuid:=gen_random_uuid();p private.connection_policy_versions;terms jsonb;
BEGIN
 SELECT id INTO STRICT req_profile FROM public.app_profiles WHERE account_id=req AND kind='REQUESTER';
 SELECT id INTO STRICT worker_profile FROM public.app_profiles WHERE account_id=worker AND kind='WORKER';
 SELECT * INTO STRICT p FROM private.connection_policy_versions WHERE policy_key='REQUESTER_SELECTION_V1' ORDER BY version DESC LIMIT 1;
 INSERT INTO public.marketplace_responses(id,need_id,worker_account_id,worker_profile_id,response_kind,status,submitted_against_need_revision,price_rsd,price_basis,covered_slots)
  VALUES(response,n,worker,worker_profile,'APPLICATION','SELECTED',1,1000,'TOTAL',slots);
 INSERT INTO public.marketplace_response_versions(response_id,version,need_revision,price_rsd,covered_slots,content_hash,price_basis) VALUES(response,1,1,1000,slots,repeat('a',64),'TOTAL');
 INSERT INTO public.need_selections(id,need_id,need_revision,selected_by_account_id,client_request_id,covered_slots,response_id,worker_account_id,worker_profile_id,selection_mode)
  VALUES(selection,n,1,req,'group-media-fixture:'||worker::text,slots,response,worker,worker_profile,'REQUESTER_SELECTS');
 INSERT INTO public.agreements(id,need_id,selection_id,selected_response_id,requester_account_id,requester_profile_id,worker_account_id,worker_profile_id,current_version,status)
  VALUES(ag,n,selection,response,req,req_profile,worker,worker_profile,1,'CONFIRMED');
 terms:=jsonb_build_object('price_rsd',1000,'priceBasis','TOTAL','currency','RSD','covered_slots',slots,'required_slots',4,'executionScope','REMOTE');
 INSERT INTO public.agreement_versions(agreement_id,version,status,terms,content_hash,created_by_account_id) VALUES(ag,1,'CONFIRMED',terms,encode(extensions.digest(terms::text,'sha256'),'hex'),req);
 INSERT INTO public.agreement_execution(agreement_id,agreement_version,mode,state) VALUES(ag,1,'REMOTE','CONFIRMED');
 INSERT INTO private.connection_activations(requester_account_id,beneficiary_account_id,client_request_id,request_hash,policy_key,policy_version,policy_snapshot,activation_reason,need_id,need_revision,selection_id,agreement_id,response_id,response_version,response_content_hash,worker_account_id,worker_profile_id,units,platform_cost_rsd,state)
  VALUES(req,req,'group-media-fixture:'||worker::text,repeat('b',64),p.policy_key,p.version,p.policy_snapshot,'SELECTION',n,1,selection,ag,response,1,repeat('a',64),worker,worker_profile,slots,0,'SATISFIED');
 RETURN ag;
END $f$;
INSERT INTO group_media_probe VALUES('a1',to_jsonb(pg_temp.group_media_add_member('00000000-0000-4000-8000-00000000bb02',2)));
DO $one$ BEGIN IF EXISTS(SELECT 1 FROM private.group_conversations_v5 WHERE need_id='00000000-0000-4000-8000-00000000bb20') THEN RAISE EXCEPTION 'GROUP_ONE_ACCOUNT_MANY_SLOTS_CREATED_GROUP';END IF;END $one$;
INSERT INTO group_media_probe VALUES('a2',to_jsonb(pg_temp.group_media_add_member('00000000-0000-4000-8000-00000000bb03',1)));
INSERT INTO group_media_probe SELECT 'group',to_jsonb(id) FROM private.group_conversations_v5 WHERE need_id='00000000-0000-4000-8000-00000000bb20';
DO $two$ BEGIN IF(SELECT count(*) FROM group_media_probe WHERE name='group')<>1 OR(SELECT count(DISTINCT account_id) FROM private.group_memberships_v5 WHERE group_id=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group') AND ended_sequence IS NULL)<>2 THEN RAISE EXCEPTION 'GROUP_TWO_ACCOUNTS_NOT_CREATED';END IF;END $two$;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $stage$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');a uuid;t jsonb;k uuid;kind text;session_id uuid;
BEGIN
 FOREACH kind IN ARRAY ARRAY['PHOTO','VOICE'] LOOP
  a:=CASE kind WHEN 'PHOTO' THEN '00000000-0000-4000-8000-00000000bb02'::uuid ELSE '00000000-0000-4000-8000-00000000bb03'::uuid END;
  session_id:=CASE kind WHEN 'PHOTO' THEN '00000000-0000-4000-8000-00000000bb12'::uuid ELSE '00000000-0000-4000-8000-00000000bb13'::uuid END;
  k:=gen_random_uuid();
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'CLAIM',jsonb_build_object('kind',kind,'sha256',repeat('a',64),'byteSize',100,'contentType',CASE kind WHEN 'PHOTO' THEN 'image/png' ELSE 'audio/mp4' END));
  IF t->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_MEDIA_CLAIM_NOT_ACQUIRED';END IF;
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'STAGE',jsonb_build_object('attemptId',t->'attemptId','sha256',repeat('b',64),'byteSize',80)||CASE kind WHEN 'PHOTO' THEN '{"width":20,"height":20}'::jsonb ELSE '{"durationMs":2500}'::jsonb END);
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'DISPATCH');
  IF t->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_MEDIA_DISPATCH_NOT_ACQUIRED';END IF;
  -- Metadata-only Storage fixture executes the real immutable namespace guard.
  INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) VALUES(CASE kind WHEN 'PHOTO' THEN 'profile-media' ELSE 'agreement-voice' END,t->>'path',a::text,jsonb_build_object('size',80,'mimetype',CASE kind WHEN 'PHOTO' THEN 'image/jpeg' ELSE 'audio/mp4' END));
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'SETTLE',jsonb_build_object('sha256',repeat('b',64),'outcome','STORED'));
  INSERT INTO group_media_probe VALUES(lower(kind),t->'receipt');
 END LOOP;
END $stage$;
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb12"}',true);
SET LOCAL ROLE authenticated;
DO $photo_send$ DECLARE p jsonb:=(SELECT doc FROM group_media_probe WHERE name='photo');r jsonb;BEGIN
 r:=public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'',(p->>'assetId')::uuid);
 IF r->>'sequence'<>'1' OR r->'idempotentReplay' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'GROUP_PHOTO_SEQUENCE_FAILED';END IF;
 IF public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'',(p->>'assetId')::uuid)->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_PHOTO_REPLAY_FAILED';END IF;
 INSERT INTO group_media_probe VALUES('photo_message',r);
 BEGIN PERFORM public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'druga poruka',(p->>'assetId')::uuid);RAISE EXCEPTION 'GROUP_REUSED_KEY_ACCEPTED';EXCEPTION WHEN invalid_parameter_value THEN NULL;END;
END $photo_send$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb03","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb13"}',true);
SET LOCAL ROLE authenticated;
DO $voice_send$ DECLARE p jsonb:=(SELECT doc FROM group_media_probe WHERE name='voice');r jsonb;BEGIN
 r:=public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'',(p->>'assetId')::uuid);
 IF r->>'sequence'<>'2' OR r->'idempotentReplay' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'GROUP_VOICE_SEQUENCE_FAILED';END IF;
 INSERT INTO group_media_probe VALUES('voice_message',r);
END $voice_send$;
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
-- An interrupted Edge operation cannot keep a claimed but unstaged slot forever.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $processing_claim$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');
 a uuid:='00000000-0000-4000-8000-00000000bb01';sess uuid:='00000000-0000-4000-8000-00000000bb11';k uuid;t jsonb;kind text;
BEGIN
 FOREACH kind IN ARRAY ARRAY['PHOTO','VOICE'] LOOP
  k:=gen_random_uuid();
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'CLAIM',jsonb_build_object('kind',kind,'sha256',repeat('a',64),'byteSize',100,'contentType',CASE kind WHEN 'PHOTO' THEN 'image/png' ELSE 'audio/mp4' END));
  IF t#>>'{receipt,state}'<>'PROCESSING' OR t->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_PROCESSING_CLAIM_NOT_ADMITTED';END IF;
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'READ');
  IF t#>>'{receipt,state}'<>'PROCESSING' THEN RAISE EXCEPTION 'GROUP_LIVE_PROCESSING_NOT_READABLE';END IF;
  INSERT INTO group_media_probe VALUES('processing_'||lower(kind),t);
 END LOOP;
END $processing_claim$;
RESET ROLE;
UPDATE private.group_media_uploads_v5 SET admitted_at=clock_timestamp()-interval '61 seconds'
 WHERE id IN(SELECT(doc#>>'{receipt,assetId}')::uuid FROM group_media_probe WHERE name IN('processing_photo','processing_voice'));
SET LOCAL ROLE service_role;
DO $processing_expired$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');
 a uuid:='00000000-0000-4000-8000-00000000bb01';sess uuid:='00000000-0000-4000-8000-00000000bb11';p jsonb;t jsonb;kind text;k uuid;fresh jsonb;
BEGIN
 FOREACH kind IN ARRAY ARRAY['PHOTO','VOICE'] LOOP
  p:=(SELECT doc FROM group_media_probe WHERE name='processing_'||lower(kind));k:=(p#>>'{receipt,clientRequestId}')::uuid;
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'STAGE',jsonb_build_object('attemptId',p->'attemptId','sha256',repeat('b',64),'byteSize',80)
   ||CASE kind WHEN 'PHOTO' THEN '{"width":20,"height":20}'::jsonb ELSE '{"durationMs":2500}'::jsonb END);
  IF t#>>'{receipt,state}'<>'FAILED' OR t->'path'<>'null'::jsonb THEN RAISE EXCEPTION 'GROUP_LATE_STAGE_NOT_FENCED';END IF;
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'READ');
  IF t#>>'{receipt,state}'<>'FAILED' THEN RAISE EXCEPTION 'GROUP_EXPIRED_PROCESSING_NOT_TERMINAL';END IF;
  fresh:=public.rpc_group_media_upload_service_v5(a,sess,g,gen_random_uuid(),'CLAIM',jsonb_build_object('kind',kind,'sha256',repeat('a',64),'byteSize',100,'contentType',CASE kind WHEN 'PHOTO' THEN 'image/png' ELSE 'audio/mp4' END));
  IF fresh->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_PROCESSING_SLOT_NOT_RELEASED';END IF;
 END LOOP;
END $processing_expired$;
RESET ROLE;
-- Lost-response negative control: a finite SQL admission lease fences a late
-- Storage transaction before an absent object becomes a terminal failure.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $unknown_dispatch$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');
 a uuid:='00000000-0000-4000-8000-00000000bb01';sess uuid:='00000000-0000-4000-8000-00000000bb11';k uuid:=gen_random_uuid();t jsonb;
BEGIN
 t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'CLAIM','{"kind":"PHOTO","sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","byteSize":100,"contentType":"image/png"}');
 t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'STAGE',jsonb_build_object('attemptId',t->'attemptId','sha256',repeat('b',64),'width',20,'height',20,'byteSize',80));
 t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'DISPATCH');
 INSERT INTO group_media_probe VALUES('unknown',t);
END $unknown_dispatch$;
RESET ROLE;
UPDATE private.group_media_uploads_v5 SET dispatch_deadline=clock_timestamp()-interval '1 second' WHERE id=(SELECT(doc#>>'{receipt,assetId}')::uuid FROM group_media_probe WHERE name='unknown');
SET LOCAL ROLE service_role;
DO $unknown_settled$ DECLARE t jsonb:=(SELECT doc FROM group_media_probe WHERE name='unknown');r jsonb;
BEGIN
 r:=public.rpc_group_media_upload_service_v5('00000000-0000-4000-8000-00000000bb01','00000000-0000-4000-8000-00000000bb11',(t#>>'{receipt,groupId}')::uuid,(t#>>'{receipt,clientRequestId}')::uuid,'READ');
 IF r#>>'{receipt,state}'<>'FAILED' OR r->>'dispatchOutcome'<>'REJECTED' THEN RAISE EXCEPTION 'GROUP_UNKNOWN_DISPATCH_NOT_SETTLED';END IF;
 BEGIN
  INSERT INTO storage.objects(bucket_id,name,owner_id,metadata)VALUES('profile-media',t->>'path','00000000-0000-4000-8000-00000000bb01','{"size":80,"mimetype":"image/jpeg"}');
  RAISE EXCEPTION 'GROUP_LATE_STORAGE_INSERT_ACCEPTED';
 EXCEPTION WHEN object_not_in_prerequisite_state THEN IF SQLERRM<>'MEDIA_ASSET_IMMUTABLE' THEN RAISE;END IF;END;
END $unknown_settled$;
RESET ROLE;

-- O28 must use the actual membership admission trigger, not a manually inserted grant.
INSERT INTO group_media_probe VALUES('a3',to_jsonb(pg_temp.group_media_add_member('00000000-0000-4000-8000-00000000bb04',1)));
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb04","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb14"}',true);
SET LOCAL ROLE authenticated;
DO $history$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');r jsonb;BEGIN
 r:=public.rpc_read_group_messages_v5(auth.uid(),g);
 IF jsonb_array_length(r->'messages')<>2 OR r#>>'{messages,0,media,kind}'<>'PHOTO' OR r#>>'{messages,1,media,kind}'<>'VOICE' THEN RAISE EXCEPTION 'GROUP_LATE_MEMBER_HISTORY_MISSING';END IF;
 PERFORM public.rpc_cancel_agreement((SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='a3'),'LAB završetak probnog učešća.',1);
END $history$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb03","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.rpc_cancel_agreement((SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='a2'),'LAB završetak probnog učešća.',1);
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $one_remaining$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');r jsonb;BEGIN
 r:=public.rpc_send_group_message_v5(auth.uid(),g,gen_random_uuid(),'Poruka pre poslednjeg izlaska.');INSERT INTO group_media_probe VALUES('last_message',r);
 PERFORM public.rpc_cancel_agreement((SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='a1'),'LAB završetak probnog učešća.',1);
END $one_remaining$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb01","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $zero$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');BEGIN
 BEGIN PERFORM public.rpc_send_group_message_v5(auth.uid(),g,gen_random_uuid(),'Nedozvoljeno nakon poslednjeg izlaska.');RAISE EXCEPTION 'GROUP_ZERO_MEMBERS_SEND_ACCEPTED';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'GROUP_READ_ONLY' THEN RAISE;END IF;END;
END $zero$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $authorization$ DECLARE p jsonb:=(SELECT doc FROM group_media_probe WHERE name='photo');m jsonb:=(SELECT doc FROM group_media_probe WHERE name='photo_message');r jsonb;BEGIN
 r:=public.rpc_group_media_read_service_v5('00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000bb14',(p->>'groupId')::uuid,(m->>'messageId')::uuid,(p->>'assetId')::uuid);
 IF r->>'bucket'<>'profile-media' THEN RAISE EXCEPTION 'GROUP_FORMER_MEMBER_HISTORY_DENIED';END IF;
 BEGIN PERFORM public.rpc_group_media_read_service_v5('00000000-0000-4000-8000-00000000bb05','00000000-0000-4000-8000-00000000bb15',(p->>'groupId')::uuid,(m->>'messageId')::uuid,(p->>'assetId')::uuid);RAISE EXCEPTION 'GROUP_FOREIGN_BINARY_READ_ACCEPTED';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 BEGIN PERFORM public.rpc_group_media_read_service_v5('00000000-0000-4000-8000-00000000bb04',gen_random_uuid(),(p->>'groupId')::uuid,(m->>'messageId')::uuid,(p->>'assetId')::uuid);RAISE EXCEPTION 'GROUP_INVALID_SESSION_ACCEPTED';EXCEPTION WHEN invalid_authorization_specification THEN NULL;END;
END $authorization$;
RESET ROLE;
DO $privacy$ DECLARE a uuid:='00000000-0000-4000-8000-00000000bb02';p private.group_media_uploads_v5;projection jsonb;dataset jsonb;patch jsonb;g uuid:=gen_random_uuid();
BEGIN
 IF NOT('private.group_media_uploads_v5'=ANY(private.closure_redaction_relations_v5())) OR private.closure_redaction_scope_v5('private.group_media_uploads_v5')<>'t.account_id=$1' THEN RAISE EXCEPTION 'GROUP_MEDIA_ERASURE_SCOPE_MISSING';END IF;
 IF NOT EXISTS(SELECT 1 FROM private.closure_dataset_catalog_v5 WHERE data_class='MEDIA_OBJECTS' AND 'private.group_media_uploads_v5'=ANY(relations)) THEN RAISE EXCEPTION 'GROUP_MEDIA_DATA_CLASS_MISSING';END IF;
 SELECT value||'{"mode":"INCLUDE"}'::jsonb INTO STRICT dataset FROM jsonb_array_elements(private.data_export_dataset_catalog()) WHERE value->>'key'='ownGroupMedia';
 projection:=private.data_export_snapshot(a,gen_random_uuid(),jsonb_build_object('delivery',jsonb_build_object('datasets',jsonb_build_array(dataset))),clock_timestamp())::jsonb;
 IF projection#>'{datasetCounts,ownGroupMedia}' IS DISTINCT FROM '1'::jsonb OR projection#>>'{datasets,ownGroupMedia,0,kind}'<>'PHOTO' OR projection::text LIKE '%group-photo-v5%' OR projection::text LIKE '%sanitized_sha256%' THEN RAISE EXCEPTION 'GROUP_MEDIA_EXPORT_PROJECTION_FAILED';END IF;
 SELECT * INTO STRICT p FROM private.group_media_uploads_v5 WHERE account_id=a;
 BEGIN PERFORM private.closure_redaction_patch_v5('private.group_media_uploads_v5',to_jsonb(p),a,g);RAISE EXCEPTION 'GROUP_MEDIA_ERASE_BEFORE_STORAGE_CLEAN';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ERASURE_STORAGE_NOT_CLEAN' THEN RAISE;END IF;END;
 patch:=private.closure_redaction_patch_v5('private.group_media_uploads_v5',to_jsonb(p)||'{"storage_path":null}',a,g);
 IF patch->>'operation'<>'DELETE' THEN RAISE EXCEPTION 'GROUP_MEDIA_ERASURE_PATCH_NOT_DELETE';END IF;
 BEGIN PERFORM private.closure_redaction_patch_v5('private.group_media_uploads_v5',to_jsonb(p)||jsonb_build_object('dispatch_state','DISPATCHING','dispatch_deadline',clock_timestamp()+interval '1 minute'),a,g);RAISE EXCEPTION 'GROUP_MEDIA_UNSETTLED_ERASURE_ACCEPTED';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ERASURE_PRODUCER_UNSETTLED' THEN RAISE;END IF;END;
 IF has_function_privilege('authenticated','public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)','EXECUTE') OR has_table_privilege('authenticated','private.group_media_uploads_v5','SELECT') THEN RAISE EXCEPTION 'GROUP_MEDIA_PRIVATE_ACL_LEAK';END IF;
END $privacy$;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT jsonb_build_object('groupMediaNativeProbe','PASS','groupMessages',(SELECT count(*) FROM private.group_messages_v5),
 'uploads',(SELECT count(*) FROM private.group_media_uploads_v5),'activeMembers',(SELECT count(*) FROM private.group_memberships_v5 WHERE ended_sequence IS NULL),
 'boundary','SQL_ROLES_AND_METADATA_ONLY_NO_EDGE_OR_PHYSICAL_DEVICE','transaction','ROLLBACK') AS qualification;
