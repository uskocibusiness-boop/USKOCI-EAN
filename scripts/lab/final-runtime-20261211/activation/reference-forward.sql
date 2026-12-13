-- Tehnički inventar 15 klasa; bez kreiranja/brisanja objekata ili aktivacije politike.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL statement_timeout='120s';
SET LOCAL lock_timeout='5s';
DO $reference_classes$
DECLARE
 expected_rows CONSTANT jsonb := '[{"code":"ACCOUNT_IDENTITY","description":"Identitet naloga i stanje povezano sa autentifikacijom; kanonski vlasnik podataka je app_accounts.","required":true,"active":true},{"code":"AGREEMENT_CORE","description":"Dogovori i njihove verzije, predlozi izmena, izvršavanje, potvrde povezivanja i članstvo u grupama.","required":true,"active":true},{"code":"AGREEMENT_MESSAGES","description":"Privatne poruke Dogovora i grupa, vidljivost poruka i relevantni događaji promena Dogovora.","required":true,"active":true},{"code":"AGREEMENT_REVIEWS","description":"Bilateralne ocene završenih Dogovora i povezani komentari/reputacija.","required":true,"active":true},{"code":"AI_VOLATILE","description":"AI razgovori, poruke, strukturisane činjenice, predlozi, pregledi i privremeni rezultati potvrđenih lokacija.","required":true,"active":true},{"code":"AUDIT_SECURITY_LOGS","description":"Tehnički i bezbednosni tragovi, evidencija zloupotreba, predmeti podrške/dokazi, postojeća evidencija AI potrošnje i porekla naloga.","required":true,"active":true},{"code":"COMMAND_LEDGERS","description":"Serverove potvrde idempotentnih radnji i oporavka, uključujući zahteve izvoza i zatvaranja naloga; bez jedinstvenog izvedenog roka.","required":true,"active":true},{"code":"LEGAL_CONSENT","description":"Evidencija prihvatanja konkretnih verzija pravnih dokumenata po nalogu.","required":true,"active":true},{"code":"MEDIA_OBJECTS","description":"Metapodaci i reference vlasničkih medija, snimci medija Dogovora i slanja fotografija/glasovnih i grupnih medija.","required":true,"active":true},{"code":"NEED_PUBLIC","description":"Javni sadržaj i stanje zadataka, uslovi, revizije i potvrđene klasifikacije zadatka.","required":true,"active":true},{"code":"NEED_SENSITIVE","description":"Privatna lokacija i detalji zadatka, geografski zapisi, dozvole pristupa i ovlašćeni lokacijski snimci.","required":true,"active":true},{"code":"NOTIFICATION_DELIVERY","description":"Podešavanja obaveštenja, uređaji, dostave i pokušaji, relevantne prilike i pomoćna stanja distribucije/čitanja.","required":true,"active":true},{"code":"PRESELECTION_QA","description":"Pitanja pre Dogovora, verzije odgovora i pripadajuće odluke.","required":true,"active":true},{"code":"PROFILE_DATA","description":"Profili, potvrđene usluge, načini i područja rada, lični termini i izjave svojstva po kategoriji.","required":true,"active":true},{"code":"RESPONSES_SELECTION","description":"Prijave, verzije prijava, pregledani snimci prijave i izbor kandidata.","required":true,"active":true}]'::jsonb;
 expected_codes jsonb;
 before_state jsonb;
 after_state jsonb;
BEGIN
 SELECT jsonb_agg(x->>'code' ORDER BY x->>'code') INTO expected_codes
 FROM jsonb_array_elements(expected_rows) x;
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'R53_REFERENCE_WRONG_LAB'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class c WHERE c.oid='private.retention_data_classes'::regclass
   AND c.relkind='r' AND NOT c.relispartition AND c.relrowsecurity AND c.relforcerowsecurity
   AND pg_get_userbyid(c.relowner)='postgres' AND c.relacl::text='{postgres=arwdDxtm/postgres}')
 OR EXISTS(SELECT 1 FROM pg_inherits WHERE inhparent='private.retention_data_classes'::regclass
   OR inhrelid='private.retention_data_classes'::regclass)
 OR EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='private.retention_data_classes'::regclass AND NOT tgisinternal)
 OR (SELECT array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text ORDER BY attnum)
   FROM pg_attribute WHERE attrelid='private.retention_data_classes'::regclass AND attnum>0 AND NOT attisdropped)
   IS DISTINCT FROM ARRAY['code:text:true','description:text:true','required:boolean:true','active:boolean:true','updated_at:timestamp with time zone:true']::text[]
 THEN RAISE EXCEPTION 'R53_REFERENCE_TABLE_CONTRACT_DRIFT'; END IF;
 LOCK TABLE private.retention_data_classes IN SHARE ROW EXCLUSIVE MODE;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules IN SHARE MODE;
 IF (SELECT jsonb_agg(data_class ORDER BY data_class) FROM private.closure_dataset_catalog_v5)
   IS DISTINCT FROM expected_codes
 OR (SELECT jsonb_agg(code ORDER BY code) FROM
   (SELECT DISTINCT x->>'dataClass' code FROM jsonb_array_elements(private.data_export_dataset_catalog()) x) classes)
   IS DISTINCT FROM expected_codes
 THEN RAISE EXCEPTION 'R53_REFERENCE_CLASS_CATALOG_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM private.retention_policy_sets)
 OR EXISTS(SELECT 1 FROM private.retention_policy_rules)
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'R53_REFERENCE_REQUIRES_UNBOUND_POLICY'; END IF;
 IF EXISTS(SELECT 1 FROM private.retention_data_classes)
 AND (SELECT jsonb_agg(to_jsonb(r)-'updated_at' ORDER BY code) FROM private.retention_data_classes r)
   IS DISTINCT FROM expected_rows
 THEN RAISE EXCEPTION 'R53_REFERENCE_EXISTING_INVENTORY_DRIFT'; END IF;
 SELECT jsonb_build_object(
  'source',private.closure_source_digest_v5(),
  'erasure',private.closure_erasure_program_digest_v5(),
  'projection',private.data_export_projection_sha_v5(),
  'legal',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions r),
  'providers',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory r),
  'processorMaps',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets r)
 ) INTO before_state;
 IF NOT EXISTS(SELECT 1 FROM private.retention_data_classes) THEN
  INSERT INTO private.retention_data_classes(code,description,required,active,updated_at)
  SELECT j->>'code',j->>'description',(j->>'required')::boolean,(j->>'active')::boolean,statement_timestamp()
  FROM jsonb_array_elements(expected_rows) j;
 END IF;
 IF (SELECT count(*) FROM private.retention_data_classes)<>15 THEN
  RAISE EXCEPTION 'R53_REFERENCE_INCOMPLETE'; END IF;
 IF EXISTS(SELECT 1 FROM private.retention_data_classes)
 AND (SELECT jsonb_agg(to_jsonb(r)-'updated_at' ORDER BY code) FROM private.retention_data_classes r)
   IS DISTINCT FROM expected_rows
 THEN RAISE EXCEPTION 'R53_REFERENCE_EXISTING_INVENTORY_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM private.retention_policy_sets)
 OR EXISTS(SELECT 1 FROM private.retention_policy_rules)
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'R53_REFERENCE_REQUIRES_UNBOUND_POLICY'; END IF;
 SELECT jsonb_build_object(
  'source',private.closure_source_digest_v5(),
  'erasure',private.closure_erasure_program_digest_v5(),
  'projection',private.data_export_projection_sha_v5(),
  'legal',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions r),
  'providers',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory r),
  'processorMaps',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets r)
 ) INTO after_state;
 IF after_state IS DISTINCT FROM before_state THEN
  RAISE EXCEPTION 'R53_REFERENCE_UNRELATED_STATE_CHANGED'; END IF;
END $reference_classes$;
SELECT jsonb_build_object('scope','R53_TECHNICAL_CLASS_REFERENCE_ONLY',
 'observedAt',clock_timestamp(),
 'classes',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY code),'[]'::jsonb) FROM private.retention_data_classes r),
 'legalDocumentRows',(SELECT count(*) FROM private.legal_document_versions),
 'policyRows',(SELECT count(*) FROM private.retention_policy_sets),
 'processorInventoryRows',(SELECT count(*) FROM private.processor_provider_inventory),
 'processorMapRows',(SELECT count(*) FROM private.processor_map_sets),
 'sourceRows',(SELECT count(*) FROM private.closure_source_v5),
 'erasureSourceRows',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'source',private.closure_source_digest_v5(),'erasure',private.closure_erasure_program_digest_v5(),
 'projection',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),'exportBinding',private.data_export_policy_binding(),
 'closureBinding',private.closure_binding_v5(),'erasureBinding',private.closure_erasure_binding_v5(),
 'retentionBinding',private.retention_execution_binding()) AS result;
COMMIT;
