-- DEV/disposable only; all synthetic fixture writes roll back.
DO $test$
DECLARE a uuid:=gen_random_uuid();b uuid:=gen_random_uuid();c uuid:=gen_random_uuid();d uuid:=gen_random_uuid();g uuid:=gen_random_uuid();
 h private.classification_turn_hints;v jsonb;binding jsonb;before_count bigint;
BEGIN
 SELECT count(*) INTO before_count FROM private.classification_turn_hints;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud)
 VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated'),
       (b,b::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
 PERFORM set_config('request.jwt.claim.role','service_role',true);
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 INSERT INTO public.ai_conversations(id,account_id,purpose,fact_schema_version) VALUES(c,a,'NEED_INTAKE','NEED_FACT_V2'),(d,b,'NEED_INTAKE','NEED_FACT_V2');
 INSERT INTO private.classification_turn_hints(conversation_id,draft_revision,service,ambiguity_prompt) VALUES(c,0,'Synthetic A','Synthetic prompt A'),(d,0,'Synthetic B','Synthetic prompt B');
 SELECT * INTO h FROM private.classification_turn_hints WHERE conversation_id=c;
 v:=public.rpc_taxonomy_get_unconsumed_turn_hint_service(c,0);
 IF v->>'service' IS DISTINCT FROM 'Synthetic A' THEN RAISE EXCEPTION 'READ_FAILED';END IF;
 IF private.closure_redaction_patch_v5('private.classification_turn_hints',to_jsonb(h),a,g) IS DISTINCT FROM '{"operation":"DELETE","patch":{}}'::jsonb
 OR private.closure_redaction_patch_v5('private.classification_turn_hints',to_jsonb(h),b,g) IS NOT NULL THEN RAISE EXCEPTION 'OWNER_PATCH_FAILED';END IF;
 binding:=jsonb_build_object('delivery',jsonb_build_object('datasets',jsonb_build_array(jsonb_build_object('key','ownClassificationHints','mode','INCLUDE','fields',jsonb_build_array('conversationId','service','ambiguityPrompt')))));
 v:=private.data_export_snapshot(a,gen_random_uuid(),binding,clock_timestamp())::jsonb;
 IF v#>>'{datasets,ownClassificationHints,0,service}' IS DISTINCT FROM 'Synthetic A' OR (v#>>'{datasetCounts,ownClassificationHints}')::int IS DISTINCT FROM 1 THEN RAISE EXCEPTION 'OWNER_EXPORT_FAILED';END IF;
 INSERT INTO private.account_closure_requests(account_id,state,revision) VALUES(a,'READY',1);
 IF public.rpc_taxonomy_get_unconsumed_turn_hint_service(c,0) IS NOT NULL THEN RAISE EXCEPTION 'CLOSING_READ_LEAK';END IF;
 v:=public.rpc_taxonomy_store_classification_turn_hint_service(c,0,'Synthetic C','REMOTE','Synthetic replacement','Synthetic reason');
 IF v->'stored' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'CLOSING_WRITE_LEAK';END IF;
 v:=public.rpc_taxonomy_consume_turn_hint_revision_service(c,0,NULL);
 IF v->'consumed' IS DISTINCT FROM '0'::jsonb THEN RAISE EXCEPTION 'CLOSING_CONSUME_LEAK';END IF;
 v:=public.rpc_taxonomy_get_unconsumed_turn_hint_service(d,0);
 IF v->>'service' IS DISTINCT FROM 'Synthetic B' THEN RAISE EXCEPTION 'PEER_READ_FAILED';END IF;
 RAISE EXCEPTION 'rollback synthetic fixtures' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b)) OR (SELECT count(*) FROM private.classification_turn_hints) IS DISTINCT FROM before_count THEN RAISE EXCEPTION 'ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: classification hint owner projection, owner erasure plan, closing read/store/consume fences, peer unaffected, fixture rollback' result;