-- Generisano iz postojećeg kandidata; tehnički inventar nije odobrenje politike.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL statement_timeout='120s';
SET LOCAL lock_timeout='5s';
DO $target$ BEGIN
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
END $target$;
LOCK TABLE private.retention_data_classes IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE private.retention_policy_sets,private.retention_policy_rules IN SHARE MODE;
DO $catalog$ BEGIN
 IF (SELECT jsonb_agg(data_class ORDER BY data_class) FROM private.closure_dataset_catalog_v5)
   IS DISTINCT FROM '["ACCOUNT_IDENTITY","AGREEMENT_CORE","AGREEMENT_MESSAGES","AGREEMENT_REVIEWS","AI_VOLATILE","AUDIT_SECURITY_LOGS","COMMAND_LEDGERS","LEGAL_CONSENT","MEDIA_OBJECTS","NEED_PUBLIC","NEED_SENSITIVE","NOTIFICATION_DELIVERY","PRESELECTION_QA","PROFILE_DATA","RESPONSES_SELECTION"]'::jsonb
 OR (SELECT jsonb_agg(code ORDER BY code) FROM
   (SELECT DISTINCT x->>'dataClass' code FROM jsonb_array_elements(private.data_export_dataset_catalog()) x) classes)
   IS DISTINCT FROM '["ACCOUNT_IDENTITY","AGREEMENT_CORE","AGREEMENT_MESSAGES","AGREEMENT_REVIEWS","AI_VOLATILE","AUDIT_SECURITY_LOGS","COMMAND_LEDGERS","LEGAL_CONSENT","MEDIA_OBJECTS","NEED_PUBLIC","NEED_SENSITIVE","NOTIFICATION_DELIVERY","PRESELECTION_QA","PROFILE_DATA","RESPONSES_SELECTION"]'::jsonb
 THEN RAISE EXCEPTION 'R53_REFERENCE_CLASS_CATALOG_DRIFT'; END IF;
END $catalog$;
DO $closed$ BEGIN
 IF EXISTS(SELECT 1 FROM private.retention_policy_sets)
 OR EXISTS(SELECT 1 FROM private.retention_policy_rules)
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'R53_REFERENCE_REQUIRES_UNBOUND_POLICY'; END IF;
END $closed$;
DO $parity$ BEGIN
 IF EXISTS(SELECT 1 FROM private.retention_data_classes)
 AND (SELECT jsonb_agg(to_jsonb(r)-'updated_at' ORDER BY code) FROM private.retention_data_classes r)
   IS DISTINCT FROM '[{"code":"ACCOUNT_IDENTITY","description":"Identitet naloga i stanje povezano sa autentifikacijom; kanonski vlasnik podataka je app_accounts.","required":true,"active":true},{"code":"AGREEMENT_CORE","description":"Dogovori i njihove verzije, predlozi izmena, izvršavanje, potvrde povezivanja i članstvo u grupama.","required":true,"active":true},{"code":"AGREEMENT_MESSAGES","description":"Privatne poruke Dogovora i grupa, vidljivost poruka i relevantni događaji promena Dogovora.","required":true,"active":true},{"code":"AGREEMENT_REVIEWS","description":"Bilateralne ocene završenih Dogovora i povezani komentari/reputacija.","required":true,"active":true},{"code":"AI_VOLATILE","description":"AI razgovori, poruke, strukturisane činjenice, predlozi, pregledi i privremeni rezultati potvrđenih lokacija.","required":true,"active":true},{"code":"AUDIT_SECURITY_LOGS","description":"Tehnički i bezbednosni tragovi, evidencija zloupotreba, predmeti podrške/dokazi, postojeća evidencija AI potrošnje i porekla naloga.","required":true,"active":true},{"code":"COMMAND_LEDGERS","description":"Serverove potvrde idempotentnih radnji i oporavka, uključujući zahteve izvoza i zatvaranja naloga; bez jedinstvenog izvedenog roka.","required":true,"active":true},{"code":"LEGAL_CONSENT","description":"Evidencija prihvatanja konkretnih verzija pravnih dokumenata po nalogu.","required":true,"active":true},{"code":"MEDIA_OBJECTS","description":"Metapodaci i reference vlasničkih medija, snimci medija Dogovora i slanja fotografija/glasovnih i grupnih medija.","required":true,"active":true},{"code":"NEED_PUBLIC","description":"Javni sadržaj i stanje zadataka, uslovi, revizije i potvrđene klasifikacije zadatka.","required":true,"active":true},{"code":"NEED_SENSITIVE","description":"Privatna lokacija i detalji zadatka, geografski zapisi, dozvole pristupa i ovlašćeni lokacijski snimci.","required":true,"active":true},{"code":"NOTIFICATION_DELIVERY","description":"Podešavanja obaveštenja, uređaji, dostave i pokušaji, relevantne prilike i pomoćna stanja distribucije/čitanja.","required":true,"active":true},{"code":"PRESELECTION_QA","description":"Pitanja pre Dogovora, verzije odgovora i pripadajuće odluke.","required":true,"active":true},{"code":"PROFILE_DATA","description":"Profili, potvrđene usluge, načini i područja rada, lični termini i izjave svojstva po kategoriji.","required":true,"active":true},{"code":"RESPONSES_SELECTION","description":"Prijave, verzije prijava, pregledani snimci prijave i izbor kandidata.","required":true,"active":true}]'::jsonb
 THEN RAISE EXCEPTION 'R53_REFERENCE_EXISTING_INVENTORY_DRIFT'; END IF;
END $parity$;
CREATE TEMP TABLE r53_reference_before ON COMMIT DROP AS SELECT
 private.closure_source_digest_v5() source,private.closure_erasure_program_digest_v5() erasure,
 private.data_export_projection_sha_v5() projection,
 (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions r) legal,
 (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory r) providers,
 (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets r) processor_maps;
INSERT INTO private.retention_data_classes(code,description,required,active,updated_at)
 SELECT j->>'code',j->>'description',(j->>'required')::boolean,(j->>'active')::boolean,statement_timestamp()
 FROM jsonb_array_elements('[{"code":"ACCOUNT_IDENTITY","description":"Identitet naloga i stanje povezano sa autentifikacijom; kanonski vlasnik podataka je app_accounts.","required":true,"active":true},{"code":"AGREEMENT_CORE","description":"Dogovori i njihove verzije, predlozi izmena, izvršavanje, potvrde povezivanja i članstvo u grupama.","required":true,"active":true},{"code":"AGREEMENT_MESSAGES","description":"Privatne poruke Dogovora i grupa, vidljivost poruka i relevantni događaji promena Dogovora.","required":true,"active":true},{"code":"AGREEMENT_REVIEWS","description":"Bilateralne ocene završenih Dogovora i povezani komentari/reputacija.","required":true,"active":true},{"code":"AI_VOLATILE","description":"AI razgovori, poruke, strukturisane činjenice, predlozi, pregledi i privremeni rezultati potvrđenih lokacija.","required":true,"active":true},{"code":"AUDIT_SECURITY_LOGS","description":"Tehnički i bezbednosni tragovi, evidencija zloupotreba, predmeti podrške/dokazi, postojeća evidencija AI potrošnje i porekla naloga.","required":true,"active":true},{"code":"COMMAND_LEDGERS","description":"Serverove potvrde idempotentnih radnji i oporavka, uključujući zahteve izvoza i zatvaranja naloga; bez jedinstvenog izvedenog roka.","required":true,"active":true},{"code":"LEGAL_CONSENT","description":"Evidencija prihvatanja konkretnih verzija pravnih dokumenata po nalogu.","required":true,"active":true},{"code":"MEDIA_OBJECTS","description":"Metapodaci i reference vlasničkih medija, snimci medija Dogovora i slanja fotografija/glasovnih i grupnih medija.","required":true,"active":true},{"code":"NEED_PUBLIC","description":"Javni sadržaj i stanje zadataka, uslovi, revizije i potvrđene klasifikacije zadatka.","required":true,"active":true},{"code":"NEED_SENSITIVE","description":"Privatna lokacija i detalji zadatka, geografski zapisi, dozvole pristupa i ovlašćeni lokacijski snimci.","required":true,"active":true},{"code":"NOTIFICATION_DELIVERY","description":"Podešavanja obaveštenja, uređaji, dostave i pokušaji, relevantne prilike i pomoćna stanja distribucije/čitanja.","required":true,"active":true},{"code":"PRESELECTION_QA","description":"Pitanja pre Dogovora, verzije odgovora i pripadajuće odluke.","required":true,"active":true},{"code":"PROFILE_DATA","description":"Profili, potvrđene usluge, načini i područja rada, lični termini i izjave svojstva po kategoriji.","required":true,"active":true},{"code":"RESPONSES_SELECTION","description":"Prijave, verzije prijava, pregledani snimci prijave i izbor kandidata.","required":true,"active":true}]'::jsonb) j
 WHERE NOT EXISTS(SELECT 1 FROM private.retention_data_classes);
DO $complete$ BEGIN
 IF (SELECT count(*) FROM private.retention_data_classes)<>15 THEN RAISE EXCEPTION 'R53_REFERENCE_INCOMPLETE'; END IF;
END $complete$;
DO $parity$ BEGIN
 IF EXISTS(SELECT 1 FROM private.retention_data_classes)
 AND (SELECT jsonb_agg(to_jsonb(r)-'updated_at' ORDER BY code) FROM private.retention_data_classes r)
   IS DISTINCT FROM '[{"code":"ACCOUNT_IDENTITY","description":"Identitet naloga i stanje povezano sa autentifikacijom; kanonski vlasnik podataka je app_accounts.","required":true,"active":true},{"code":"AGREEMENT_CORE","description":"Dogovori i njihove verzije, predlozi izmena, izvršavanje, potvrde povezivanja i članstvo u grupama.","required":true,"active":true},{"code":"AGREEMENT_MESSAGES","description":"Privatne poruke Dogovora i grupa, vidljivost poruka i relevantni događaji promena Dogovora.","required":true,"active":true},{"code":"AGREEMENT_REVIEWS","description":"Bilateralne ocene završenih Dogovora i povezani komentari/reputacija.","required":true,"active":true},{"code":"AI_VOLATILE","description":"AI razgovori, poruke, strukturisane činjenice, predlozi, pregledi i privremeni rezultati potvrđenih lokacija.","required":true,"active":true},{"code":"AUDIT_SECURITY_LOGS","description":"Tehnički i bezbednosni tragovi, evidencija zloupotreba, predmeti podrške/dokazi, postojeća evidencija AI potrošnje i porekla naloga.","required":true,"active":true},{"code":"COMMAND_LEDGERS","description":"Serverove potvrde idempotentnih radnji i oporavka, uključujući zahteve izvoza i zatvaranja naloga; bez jedinstvenog izvedenog roka.","required":true,"active":true},{"code":"LEGAL_CONSENT","description":"Evidencija prihvatanja konkretnih verzija pravnih dokumenata po nalogu.","required":true,"active":true},{"code":"MEDIA_OBJECTS","description":"Metapodaci i reference vlasničkih medija, snimci medija Dogovora i slanja fotografija/glasovnih i grupnih medija.","required":true,"active":true},{"code":"NEED_PUBLIC","description":"Javni sadržaj i stanje zadataka, uslovi, revizije i potvrđene klasifikacije zadatka.","required":true,"active":true},{"code":"NEED_SENSITIVE","description":"Privatna lokacija i detalji zadatka, geografski zapisi, dozvole pristupa i ovlašćeni lokacijski snimci.","required":true,"active":true},{"code":"NOTIFICATION_DELIVERY","description":"Podešavanja obaveštenja, uređaji, dostave i pokušaji, relevantne prilike i pomoćna stanja distribucije/čitanja.","required":true,"active":true},{"code":"PRESELECTION_QA","description":"Pitanja pre Dogovora, verzije odgovora i pripadajuće odluke.","required":true,"active":true},{"code":"PROFILE_DATA","description":"Profili, potvrđene usluge, načini i područja rada, lični termini i izjave svojstva po kategoriji.","required":true,"active":true},{"code":"RESPONSES_SELECTION","description":"Prijave, verzije prijava, pregledani snimci prijave i izbor kandidata.","required":true,"active":true}]'::jsonb
 THEN RAISE EXCEPTION 'R53_REFERENCE_EXISTING_INVENTORY_DRIFT'; END IF;
END $parity$;
DO $closed$ BEGIN
 IF EXISTS(SELECT 1 FROM private.retention_policy_sets)
 OR EXISTS(SELECT 1 FROM private.retention_policy_rules)
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'R53_REFERENCE_REQUIRES_UNBOUND_POLICY'; END IF;
END $closed$;
DO $unchanged$ BEGIN
 IF EXISTS(SELECT 1 FROM r53_reference_before b WHERE b.source IS DISTINCT FROM private.closure_source_digest_v5()
 OR b.erasure IS DISTINCT FROM private.closure_erasure_program_digest_v5()
 OR b.projection IS DISTINCT FROM private.data_export_projection_sha_v5()
 OR b.legal IS DISTINCT FROM (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions r)
 OR b.providers IS DISTINCT FROM (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory r)
 OR b.processor_maps IS DISTINCT FROM (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets r))
 THEN RAISE EXCEPTION 'R53_REFERENCE_UNRELATED_STATE_CHANGED'; END IF;
END $unchanged$;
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
