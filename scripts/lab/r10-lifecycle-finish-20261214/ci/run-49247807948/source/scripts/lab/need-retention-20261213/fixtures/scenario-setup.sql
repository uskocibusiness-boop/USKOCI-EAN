-- Disposable LOCAL transaction only. The caller owns the database/transaction.
-- This file has no managed-platform mocks. Its temporary helpers use actual
-- Auth/application triggers, cancellation, policy binding, holds and executor.
-- Historical terminal preparation changes one clock assignment only, executes
-- the canonical transition, then restores its exact source before any work.
CREATE TEMP TABLE o10_fixture_source (
  original_definition text NOT NULL, original_body_md5 text NOT NULL,
  source_sha text NOT NULL, erasure_sha text NOT NULL, schema_sha text NOT NULL
) ON COMMIT DROP;

CREATE FUNCTION pg_temp.o10_assert(ok boolean, label text) RETURNS void
LANGUAGE plpgsql AS $fixture$
BEGIN IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'O10_FIXTURE_ASSERT: %',label;END IF;END $fixture$;

CREATE FUNCTION pg_temp.o10_auth(account uuid,role text DEFAULT 'authenticated') RETURNS void
LANGUAGE plpgsql AS $fixture$
BEGIN PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',account,'role',role)::text,true);END $fixture$;

CREATE FUNCTION pg_temp.o10_account(account uuid) RETURNS uuid
LANGUAGE plpgsql AS $fixture$
DECLARE profile uuid;
BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data)
 VALUES(account,account::text||'@fixture.invalid',clock_timestamp(),
  '{"adult_self_attested_v1":true,"full_name":"O10 local fixture"}');
 PERFORM pg_temp.o10_auth(account);
 SELECT id INTO STRICT profile FROM public.app_profiles WHERE account_id=account AND kind='REQUESTER';
 RETURN profile;
END $fixture$;

CREATE FUNCTION pg_temp.o10_need(need uuid,account uuid) RETURNS uuid
LANGUAGE plpgsql AS $fixture$
BEGIN
 PERFORM pg_temp.o10_auth(account);
 INSERT INTO public.needs(id,requester_account_id,requester_profile_id,title,description,category,mode)
 SELECT need,account,id,'O10 task','Task exclusive fixture content','Fixture category','OFFERS'
 FROM public.app_profiles WHERE account_id=account AND kind='REQUESTER';
 RETURN need;
END $fixture$;

CREATE FUNCTION pg_temp.o10_storage_fixture(account uuid,need uuid,conversation uuid,
 asset uuid,object_path text,sha256 text,byte_size integer) RETURNS void
LANGUAGE plpgsql AS $fixture$
BEGIN
 PERFORM pg_temp.o10_assert(object_path=account::text||'/v5/'||asset::text||'/'||sha256||'.jpg'
  AND sha256~'^[0-9a-f]{64}$' AND byte_size>0,'exact real Storage fixture path');
 PERFORM pg_temp.o10_need(need,account);
 INSERT INTO public.ai_conversations(id,account_id,purpose,status,bound_need_id,fact_schema_version)
 VALUES(conversation,account,'NEED_INTAKE','OPEN',need,'NEED_FACT_V2');
 INSERT INTO private.owned_media_assets(id,account_id,scope,conversation_id,client_request_id,
  input_sha256,input_bytes,input_type,state,dispatch_state,sanitized_sha256,storage_path,width,height,byte_size)
 VALUES(asset,account,'TASK',conversation,asset,sha256,byte_size,'image/jpeg','READY','NOT_DISPATCHED',
  sha256,object_path,1,1,byte_size);
 -- No storage.objects insert or physical absence assertion is performed here.
 -- Native callers upload/read/delete the actual bytes through Storage HTTP.
END $fixture$;

CREATE FUNCTION pg_temp.o10_terminal(need uuid,historical_at timestamptz DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql AS $fixture$
DECLARE original text; original_md5 text; prepared text; result jsonb; account uuid;
 anchor constant text:='NEW.retention_terminal_at:=clock_timestamp();';
BEGIN
 SELECT requester_account_id INTO STRICT account FROM public.needs WHERE id=need;
 PERFORM pg_temp.o10_auth(account);
 SELECT pg_get_functiondef(p.oid),md5(p.prosrc) INTO STRICT original,original_md5
 FROM pg_proc p WHERE p.oid='private.retention_need_terminal_clock()'::regprocedure;
 IF historical_at IS NOT NULL THEN
  PERFORM pg_temp.o10_assert(historical_at<clock_timestamp(),'historical fixture must predate now');
  PERFORM pg_temp.o10_assert((length(original)-length(replace(original,anchor,'')))/length(anchor)=1,'single clock assignment');
  prepared:=replace(original,anchor,format('NEW.retention_terminal_at:=TIMESTAMPTZ %L;',historical_at));
  EXECUTE prepared;
 END IF;
 BEGIN result:=public.rpc_cancel_need(need,1);
 EXCEPTION WHEN OTHERS THEN EXECUTE original;RAISE;END;
 EXECUTE original;
 PERFORM pg_temp.o10_assert((SELECT md5(prosrc)=original_md5 AND pg_get_functiondef(oid)=original
  FROM pg_proc WHERE oid='private.retention_need_terminal_clock()'::regprocedure),'exact terminal source restored');
 RETURN result;
END $fixture$;

CREATE FUNCTION pg_temp.o10_enable_source() RETURNS void
LANGUAGE plpgsql AS $fixture$
DECLARE original text; original_md5 text; admitted text; anchor text; hashes text[];
BEGIN
 PERFORM pg_temp.o10_assert(NOT private.retention_ai_source_ready(),'original readiness remains closed');
 PERFORM pg_temp.o10_assert(NOT EXISTS(SELECT 1 FROM pg_temp.o10_fixture_source),'one temporary admission');
 SELECT pg_get_functiondef(p.oid),md5(p.prosrc) INTO STRICT original,original_md5
 FROM pg_proc p WHERE p.oid='private.retention_ai_source_ready()'::regprocedure;
 SELECT array_agg(m[1]) INTO hashes FROM regexp_matches(original,
  'private\.closure_source_digest_v5\(\)=''([0-9a-f]{64})''','g') m;
 PERFORM pg_temp.o10_assert(cardinality(hashes)=1,'one exact final source seal');
 INSERT INTO pg_temp.o10_fixture_source VALUES(original,original_md5,
  private.closure_source_digest_v5(),private.closure_erasure_program_digest_v5(),private.closure_schema_digest_v5_139());
 anchor:='private.closure_source_digest_v5()='''||hashes[1]||'''';
 admitted:=replace(original,anchor,'private.closure_source_digest_v5()='''||private.closure_source_digest_v5()||'''');
 EXECUTE admitted;
 PERFORM pg_temp.o10_assert(private.retention_ai_source_ready(),'all real structural readiness guards and local exact seal');
 PERFORM pg_temp.o10_assert((SELECT source_sha=private.closure_source_digest_v5()
  AND erasure_sha=private.closure_erasure_program_digest_v5() AND schema_sha=private.closure_schema_digest_v5_139()
  FROM pg_temp.o10_fixture_source),'admission leaves all three source seals unchanged');
END $fixture$;

CREATE FUNCTION pg_temp.o10_restore_source() RETURNS void
LANGUAGE plpgsql AS $fixture$
DECLARE r record;
BEGIN
 SELECT * INTO STRICT r FROM pg_temp.o10_fixture_source;
 EXECUTE r.original_definition;
 PERFORM pg_temp.o10_assert((SELECT md5(prosrc)=r.original_body_md5 AND pg_get_functiondef(oid)=r.original_definition
  FROM pg_proc WHERE oid='private.retention_ai_source_ready()'::regprocedure),'exact readiness source restored');
 PERFORM pg_temp.o10_assert(NOT private.retention_ai_source_ready(),'restored production gate is closed');
 PERFORM pg_temp.o10_assert(r.source_sha=private.closure_source_digest_v5()
  AND r.erasure_sha=private.closure_erasure_program_digest_v5() AND r.schema_sha=private.closure_schema_digest_v5_139(),
  'restored source schema and erasure seals');
 DELETE FROM pg_temp.o10_fixture_source;
END $fixture$;
