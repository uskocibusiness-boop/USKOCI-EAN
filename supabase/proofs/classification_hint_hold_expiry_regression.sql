-- DEV/disposable only. All fixtures rolled back.
DO $test$
DECLARE a uuid:=gen_random_uuid();b uuid:=gen_random_uuid();c uuid:=gen_random_uuid();d uuid:=gen_random_uuid();h1 uuid:=gen_random_uuid();h2 uuid:=gen_random_uuid();h3 uuid:=gen_random_uuid();v jsonb;n bigint;
BEGIN
 SELECT count(*) INTO n FROM private.classification_turn_hints;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud) VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated'),(b,b::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
 PERFORM set_config('request.jwt.claim.role','service_role',true);PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 INSERT INTO public.ai_conversations(id,account_id,purpose,fact_schema_version) VALUES(c,a,'NEED_INTAKE','NEED_FACT_V2'),(d,b,'NEED_INTAKE','NEED_FACT_V2');
 INSERT INTO private.classification_turn_hints(id,conversation_id,draft_revision,service,ambiguity_prompt,created_at) VALUES
 (h1,c,0,'Expired own','Synthetic own prompt',clock_timestamp()-interval '8 days'),
 (h2,d,0,'Expired peer','Synthetic peer prompt',clock_timestamp()-interval '8 days'),
 (h3,c,0,'Current own','Synthetic active prompt',clock_timestamp());
 v:=public.rpc_set_retention_hold(a,c,'fixture-hold',true,0);
 IF v->'active' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'HOLD_SETUP';END IF;
 v:=public.rpc_taxonomy_store_classification_turn_hint_service(c,0,'Current own',NULL,'Synthetic active prompt',NULL);
 IF (SELECT count(*) FROM private.classification_turn_hints WHERE conversation_id=c)<>2 THEN RAISE EXCEPTION 'HELD_EXACT_DUPLICATE';END IF;
 v:=public.rpc_taxonomy_store_classification_turn_hint_service(c,0,'New own','REMOTE','Synthetic new prompt',NULL);
 IF v->'stored' IS DISTINCT FROM 'true'::jsonb OR (SELECT count(*) FROM private.classification_turn_hints WHERE conversation_id=c)<>3 OR NOT EXISTS(SELECT 1 FROM private.classification_turn_hints WHERE id=h1) OR NOT EXISTS(SELECT 1 FROM private.classification_turn_hints WHERE id=h3) THEN RAISE EXCEPTION 'HELD_CONTENT_LOST';END IF;
 v:=public.rpc_taxonomy_get_unconsumed_turn_hint_service(c,0);
 IF v->>'service' IS DISTINCT FROM 'New own' THEN RAISE EXCEPTION 'HELD_LATEST_READ';END IF;
 v:=public.rpc_set_retention_hold(a,c,'fixture-hold',false,1);
 v:=public.rpc_taxonomy_store_classification_turn_hint_service(c,0,'After release',NULL,'Synthetic released prompt',NULL);
 IF (SELECT count(*) FROM private.classification_turn_hints WHERE conversation_id=c)<>1 OR NOT EXISTS(SELECT 1 FROM private.classification_turn_hints WHERE id=h2) THEN RAISE EXCEPTION 'CROSS_OWNER_OR_REPLACE';END IF;
 RAISE EXCEPTION 'rollback' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b)) OR (SELECT count(*) FROM private.classification_turn_hints)<>n THEN RAISE EXCEPTION 'ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: held expired/current hint preservation, exact replay, latest read, release and same-conversation cleanup, peer unchanged, rollback' result;