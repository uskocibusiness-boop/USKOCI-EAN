-- Sintetički ulaz u jednoj owned transakciji. Nema pravne aktivacije ili hosted podataka.
DO $claims$ BEGIN PERFORM set_config('request.jwt.claims','{}',true);END $claims$;
INSERT INTO auth.users(id,email,created_at,raw_app_meta_data,raw_user_meta_data)
 SELECT ('00000000-0000-4000-8000-00000000d10'||i)::uuid,'o10-'||i||'@qualification.invalid',clock_timestamp(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  jsonb_build_object('full_name','Sintetički O10 nalog '||i,'adult_self_attested_v1',true)
 FROM generate_series(1,2) i;
INSERT INTO private.legal_document_versions(id,document_kind,version_label,content_sha256,public_url,published_at,effective_at,is_active)
 VALUES('00000000-0000-4000-8000-00000000d180','PRIVACY','O10-SYNTHETIC-ROLLBACK',repeat('a',64),
  'https://qualification.invalid/privacy',clock_timestamp()-interval '1 minute',clock_timestamp()-interval '1 minute',true);
INSERT INTO private.retention_data_classes(code,description,required,active)
 SELECT DISTINCT x->>'dataClass','Sintetička SQL proba, bez pravnog odobrenja',true,true
 FROM jsonb_array_elements(private.data_export_dataset_catalog()) x ON CONFLICT(code) DO NOTHING;
INSERT INTO private.retention_policy_sets(id,policy_version,counsel_reference,effective_at,published_at)
 VALUES('00000000-0000-4000-8000-00000000d181','O10-SYNTHETIC-ROLLBACK','SYNTHETIC_NO_LEGAL_APPROVAL',
  clock_timestamp()-interval '1 minute',clock_timestamp()-interval '1 minute');
INSERT INTO private.retention_policy_rules(policy_id,data_class,purpose,retention_period_text,deletion_trigger,exception_rule,legal_basis_reference)
 SELECT '00000000-0000-4000-8000-00000000d181',code,'Sintetička proba','TEST ONLY','TEST ONLY','TEST ONLY','SYNTHETIC_NO_LEGAL_APPROVAL'
 FROM private.retention_data_classes WHERE active AND required;
DO $policy$ DECLARE m jsonb;BEGIN
 m:=jsonb_build_object('schemaVersion',1,'adapterVersion','P3_AI_ABANDONED_UNBOUND_V1','dataClass','AI_VOLATILE',
  'dataset','AI_ABANDONED_UNBOUND','action','DELETE','trigger','OBSERVED_ABANDONMENT','retentionSeconds',2592000,
  'privacyDocumentId','00000000-0000-4000-8000-00000000d180','privacyContentSha256',repeat('a',64),
  'taskRetention','{"schemaVersion":1,"dataset":"NEED_TERMINAL_NO_AGREEMENT","action":"DELETE","trigger":"OBSERVED_TERMINAL_WITHOUT_AGREEMENT","retentionSeconds":2592000}'::jsonb);
 UPDATE private.retention_policy_sets SET retention_execution=m||jsonb_build_object('contentSha256',encode(sha256(convert_to(m::text,'UTF8')),'hex'))
 WHERE id='00000000-0000-4000-8000-00000000d181';
 IF private.retention_execution_binding()->'taskRetentionSeconds' IS DISTINCT FROM '2592000'::jsonb
 THEN RAISE EXCEPTION 'O10_NATIVE_SINTETICKA_POLITIKA_NIJE_VALIDNA';END IF;
END $policy$;

CREATE FUNCTION pg_temp.o10_task(p_need_id uuid,age_days integer,graph boolean DEFAULT true) RETURNS void
 LANGUAGE plpgsql SET search_path=pg_catalog AS $task$
DECLARE a uuid:='00000000-0000-4000-8000-00000000d101';b uuid:='00000000-0000-4000-8000-00000000d102';p private.publication_policy_bundles;
BEGIN
 INSERT INTO public.needs(id,requester_account_id,requester_profile_id,status,title,description,category,required_slots,schedule_kind,mode,requester_price_rsd,price_basis,execution_location_mode)
 SELECT p_need_id,a,profile.id,'DRAFT','Sintetički O10 zadatak','Izolovani retention scenario','Tehničko crtanje',1,'REMOTE_ANYTIME','MY_PRICE',1000,'TOTAL','REMOTE'
 FROM public.app_profiles profile WHERE profile.account_id=a AND profile.kind='REQUESTER';
 IF NOT FOUND THEN RAISE EXCEPTION 'O10_NATIVE_AUTH_PROFIL_NEDOSTAJE';END IF;
 IF graph THEN
  INSERT INTO public.need_sensitive(need_id,exact_address,access_notes) VALUES(p_need_id,'Sintetička privatna lokacija','Sintetički pristup');
  SELECT * INTO STRICT p FROM private.publication_policy_bundles ORDER BY policy_id,version LIMIT 1;
  INSERT INTO private.need_publication_decisions(need_id,need_revision,fingerprint_schema_version,canonical_fingerprint,private_materiality_marker,
   public_geography_snapshot,public_media_refs,policy_bundle_id,policy_id,policy_version,jurisdiction,rule_ids,rule_provenance_snapshot,outcome,safe_reason_codes,
   decision_source,reviewer_provenance,service_provenance,decision_identity)
  VALUES(p_need_id,1,'NEED_PUBLICATION_FINGERPRINT_V1',repeat('b',64),repeat('c',64),'{}','{}',p.id,p.policy_id,p.version,p.jurisdiction,
   ARRAY['O10_SYNTHETIC'], '[]','ALLOW','{}','SYNTHETIC_SQL_FIXTURE','{}','{}',encode(sha256(convert_to(p_need_id::text,'UTF8')),'hex'));
  INSERT INTO public.opportunity_deliveries(worker_account_id,worker_profile_id,need_id,need_revision,match_score,score_components,reason_codes,status)
  SELECT b,profile.id,p_need_id,1,1,'{}','{}','EXPIRED' FROM public.app_profiles profile WHERE profile.account_id=b AND profile.kind='WORKER';
 END IF;
 IF age_days IS NOT NULL THEN
  PERFORM set_config('uskoci.need_lifecycle','CANCEL_NEED',true);
  UPDATE public.needs SET status='CANCELLED' WHERE needs.id=p_need_id;
  -- Samo kontrola sintetičkog sata. Stvarni guard se odmah vraća; sve kasnije
  -- provere i DELETE operacije izvršavaju sve originalne triggere.
  ALTER TABLE public.needs DISABLE TRIGGER needs_guard_write;
  UPDATE public.needs SET retention_terminal_at=clock_timestamp()-make_interval(days=>age_days) WHERE needs.id=p_need_id;
  ALTER TABLE public.needs ENABLE TRIGGER needs_guard_write;
 END IF;
END $task$;
