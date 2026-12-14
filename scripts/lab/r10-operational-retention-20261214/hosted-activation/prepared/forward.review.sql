BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL search_path=pg_catalog;
SET LOCAL timezone='UTC';
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name='r10_operational_retention_20261214')<>1
 OR current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_WRONG_TARGET_OR_SOURCE';END IF;
END $target$;
SELECT pg_advisory_xact_lock(hashtextextended('uskoci:operational850:source-admission',0));
LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,
 private.legal_document_versions,private.processor_map_sets,private.processor_provider_inventory,
 private.closure_source_v5,private.closure_erasure_source_v5,
 private.retention_jobs,private.retention_storage_actions,private.closure_executions_v5,
 public.data_export_requests,private.data_export_artifacts IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE public.notification_deliveries IN SHARE MODE;
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name='r10_operational_retention_20261214')<>1
 OR current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_WRONG_TARGET_OR_SOURCE';END IF;
END $target$;
DO $engine$ BEGIN
 IF current_setting('server_version_num')::integer<>170011
 OR current_setting('composite_type_mismatch',true) IS DISTINCT FROM NULL
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_ENGINE_CHANGED';END IF;
END $engine$;
DO $r10_config$
DECLARE
 input CONSTANT jsonb := $r10_input${"policy":{"schemaVersion":"USKOCI_R10_OPERATIONAL_APPROVED_CONFIGURATION_V1","sourceCommit":"28de5f7e014b040c8394ec2122f59aa588273bd2","projectRef":"fvyqqudqvizjrxaflhex","policyId":"aead87c3-0d8b-50c4-9463-bdcefcaca314","policyVersion":"R53-O10-LAB-20261213-c8","counselReference":"Owner O-09 (2026-12-05) and O-10; recovered owner R53 source continuity (2026-12-13). No independent new counsel, processor or runtime attestation is asserted.","authority":{"archivePath":"docs/plan/proofs/legal-r53-source-20261213/USKOCI_R53_CLOUDFLARE_PRODUKCIJA.zip","archiveSha256":"e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c","ownerDecisions":["O-09","O-10"],"continuityPath":"scripts/lab/final-runtime-20261211/legal-approval-continuity.json","privacyArchivePath":"legal/politika-privatnosti.html","closureArchivePath":"legal/brisanje-naloga.html","scope":"Existing approved first-release retention criteria; configuration does not attest provider accounts or activate public production."},"documents":[{"id":"444f4c6f-e248-5c2f-b11b-cd1f3a43f250","documentKind":"TERMS","versionLabel":"1.0-R53-LAB","contentSha256":"5df6cec657af16c806356807e74a82e8822d8829c06d9b4040068b08c0a2eb3a","publicUrl":"https://uskoci.rs/legal/uslovi-koriscenja"},{"id":"a05495fe-659b-54c8-86a8-f1907c2798c3","documentKind":"PRIVACY","versionLabel":"1.0-R53-LAB","contentSha256":"05cd9cd445a44815a9bf0c806e43250d07c393cd9aa6a18d3e6c256b3d044715","publicUrl":"https://uskoci.rs/legal/politika-privatnosti"}],"execution":{"ai":{"schemaVersion":1,"adapterVersion":"P3_AI_ABANDONED_UNBOUND_V1","dataClass":"AI_VOLATILE","dataset":"AI_ABANDONED_UNBOUND","action":"DELETE","trigger":"OBSERVED_ABANDONMENT","retentionSeconds":2592000},"needTerminal":{"schemaVersion":1,"adapterVersion":"O10_NEED_TERMINAL_UNAGREED_V1","dataset":"NEED_TERMINAL_UNAGREED","dataClass":"NEED_PUBLIC","action":"DELETE","trigger":"SERVER_TERMINAL_TRANSITION","retentionSeconds":2592000,"preciseLocationAction":"PURPOSE_END","subject":"NEVER_AGREED"},"legalConsent":{"schemaVersion":1,"adapterVersion":"R53_LEGAL_CONSENT_CLOSED_V1","dataset":"LEGAL_CONSENT_CLOSED","dataClass":"LEGAL_CONSENT","action":"DELETE","trigger":"CONFIRMED_ACCOUNT_CLOSED","calendarYears":3,"calendarZone":"UTC"},"export":{"schemaVersion":"USKOCI_EXPORT_DELIVERY_V2","projectionVersion":"OWN_ACCOUNT_V5_20","projectionSha256":"43149b7cd6decd51e7b748bd9ddb4f7d42facf006655e076785d9f8004f1bd01","artifactLifetimeSeconds":604800,"snapshotLifetimeSeconds":604800,"downloadLifetimeSeconds":300,"cleanupMode":"DELETE_EXPORT_COPY","snapshotCleanupMode":"DELETE_TEMP_SNAPSHOT"},"agreementMessages":{"schemaVersion":1,"adapterVersion":"R53_AGREEMENT_MESSAGES_COMPLETED_V1","dataset":"AGREEMENT_MESSAGES","dataClass":"AGREEMENT_MESSAGES","action":"REDACT_CONTENT_AND_DELETE_MEDIA","trigger":"CANONICAL_COMPLETED_AGREEMENT","calendarYears":1,"calendarZone":"UTC"},"unfinishedUpload":{"schemaVersion":1,"adapterVersion":"R53_UNFINISHED_UPLOAD_V1","dataset":"MEDIA_UPLOAD_UNFINISHED","dataClass":"MEDIA_OBJECTS","action":"DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT","trigger":"SERVER_UPLOAD_ADMISSION","retentionSeconds":86400,"scope":"PROCESSING_STAGED_ONLY"},"agreementCore":{"schemaVersion":1,"adapterVersion":"R53_AGREEMENT_CORE_COMPLETED_V1","dataset":"AGREEMENT_CORE","dataClass":"AGREEMENT_CORE","action":"MINIMIZE_COMPLETED_PRESERVE_RECEIPTS","trigger":"CANONICAL_COMPLETED_AGREEMENT","calendarYears":3,"calendarZone":"UTC"},"technicalLogs":{"schemaVersion":1,"adapterVersion":"R53_TECHNICAL_LOGS_V1","dataset":"TECHNICAL_LOGS_30D","dataClass":"AUDIT_SECURITY_LOGS","action":"DELETE_SETTLED_OPERATIONS","trigger":"SERVER_EVENT_CREATED_AT","scope":"SETTLED_EXPORT_RETENTION_EVENTS_ONLY","retentionSeconds":2592000},"notificationTechnical":{"schemaVersion":1,"adapterVersion":"R53_NOTIFICATION_TECHNICAL_V1","dataset":"NOTIFICATION_TECHNICAL_30D","dataClass":"NOTIFICATION_DELIVERY","action":"MINIMIZE_TERMINAL_TRANSPORT_PRESERVE_REPLAY","trigger":"SERVER_EVENT_CREATED_AT","scope":"PUSH_ONLY_TERMINAL_TRANSPORT","retentionSeconds":2592000},"securityLogs":{"schemaVersion":1,"adapterVersion":"R53_SECURITY_ACCESS_LOGS_V1","dataset":"SECURITY_LOGS_90D","dataClass":"AUDIT_SECURITY_LOGS","action":"DELETE_ACCESS_LOGS_PRESERVE_CASES","trigger":"SERVER_EVENT_CREATED_AT","scope":"OPERATOR_ACCESS_AND_BLOCK_EVENTS_ONLY","retentionSeconds":7776000}},"rules":[{"code":"ACCOUNT_IDENTITY","description":"Identitet naloga i stanje povezano sa autentifikacijom; kanonski vlasnik podataka je app_accounts.","purpose":"Pružanje naloga i bezbednog pristupa usluzi.","retentionPeriodText":"Dok je nalog aktivan i podaci potrebni za tu svrhu; pri zatvaranju stvarno uklanjanje nepotrebnih ličnih podataka uz konkretne opravdane izuzetke.","deletionTrigger":"Zatvaranje naloga ili prestanak konkretne svrhe; zajednički zapisi se obrađuju uz prava drugih lica.","exceptionRule":"Samo konkretna zakonska obaveza ili pravni zahtev, ograničen sadržaj, pristup i trajanje, uz preispitivanje potrebe.","legalBasisReference":"R53 Politika privatnosti §§2–4,6; Brisanje naloga §§2–3."},{"code":"AGREEMENT_CORE","description":"Dogovori i njihove verzije, predlozi izmena, izvršavanje, potvrde povezivanja i članstvo u grupama.","purpose":"Izvršenje saradnje i dokaz preuzetih obaveza.","retentionPeriodText":"Tokom saradnje; osnovni podaci o završenom Dogovoru 3 kalendarske godine od završetka.","deletionTrigger":"Završetak Dogovora i istek roka; nepotrebni lični podaci pri zatvaranju naloga uklanjaju se uz prava drugih učesnika.","exceptionRule":"Konkretna zakonska obaveza ili pravni zahtev samo za neophodne podatke i opravdano trajanje, uz ograničen pristup.","legalBasisReference":"R53 Politika privatnosti §§3–4,6; Brisanje naloga §§2–3."},{"code":"AGREEMENT_MESSAGES","description":"Privatne poruke Dogovora i grupa, vidljivost poruka i relevantni događaji promena Dogovora.","purpose":"Dogovaranje i izvršenje konkretne saradnje.","retentionPeriodText":"Poruke, fotografije i glasovne poruke u Dogovoru 1 kalendarsku godinu od završetka.","deletionTrigger":"Istek roka nakon završetka; nepotreban lični sadržaj uklanja se pri zatvaranju naloga uz prava drugih učesnika.","exceptionRule":"Konkretno neophodan dokaz pod ograničenim pristupom i uz preispitivanje opravdane potrebe.","legalBasisReference":"R53 Politika privatnosti §§3–4,6; Brisanje naloga §§2–3."},{"code":"AGREEMENT_REVIEWS","description":"Bilateralne ocene završenih Dogovora i povezani komentari/reputacija.","purpose":"Pouzdanost saradnje i zajednička reputacija naloga.","retentionPeriodText":"Dok postoji opravdana svrha za reputaciju i zajedničke zapise, uz procenu prilikom brisanja naloga; nema izmišljenog jedinstvenog numeričkog roka.","deletionTrigger":"Prestanak opravdane svrhe ili procena sadržaja pri zatvaranju naloga.","exceptionRule":"Prava drugih učesnika i konkretna zakonska obaveza ili pravni zahtev samo u neophodnom obimu.","legalBasisReference":"R53 Politika privatnosti §§3–4,6; Brisanje naloga §§2–3."},{"code":"AI_VOLATILE","description":"AI razgovori, poruke, strukturisane činjenice, predlozi, pregledi i privremeni rezultati potvrđenih lokacija.","purpose":"Priprema i potvrđivanje korisnikovog zadatka ili sposobnosti.","retentionPeriodText":"Nezavršeni AI razgovori i nacrti 30 dana od završetka ili utvrđene neaktivnosti, prema vrsti podataka. Vezane task-only kopije slede task svrhu; ovaj izvršivi adapter pokriva samo napuštene nevezane razgovore.","deletionTrigger":"Utvrđena neaktivnost plus 30 dana; za task-only preciznu lokaciju prestanak svrhe.","exceptionRule":"Postojeći konkretni account/conversation hold, samo neophodan sadržaj i opravdano trajanje; shared razgovor ne briše se kao task-only.","legalBasisReference":"R53 Politika privatnosti §§2–4,6; Brisanje naloga §§2–3; O-09/O-10."},{"code":"AUDIT_SECURITY_LOGS","description":"Tehnički i bezbednosni tragovi, evidencija zloupotreba, predmeti podrške/dokazi, postojeća evidencija AI potrošnje i porekla naloga.","purpose":"Pouzdanost usluge, bezbednost i konkretna obrada prijava.","retentionPeriodText":"Tehnički zapisi 30 dana; bezbednosni zapisi 90 dana. Obični upiti podrške samo dok su potrebni; opravdani dokazi do 3 godine od relevantnog završetka uz procenu potrebe. Zakonska evidencija reklamacija najmanje 2 godine od podnošenja samo kada je obavezna.","deletionTrigger":"Istek odgovarajućeg podtipnog roka ili prestanak potrebe; nema blanket 90-dnevnog pravila za sve relacije klase.","exceptionRule":"Samo konkretna zakonska obaveza ili pravni zahtev uz ograničenje sadržaja, pristupa i trajanja.","legalBasisReference":"R53 Politika privatnosti §§3–4,6; Brisanje naloga §3."},{"code":"COMMAND_LEDGERS","description":"Serverove potvrde idempotentnih radnji i oporavka, uključujući zahteve izvoza i zatvaranja naloga; bez jedinstvenog izvedenog roka.","purpose":"Pouzdan oporavak korisničkih radnji, idempotentnost i dokaz njihovog ishoda.","retentionPeriodText":"Tehnički zapisi 30 dana; task-only sadržaj sledi 30-dnevni rok zadatka bez Dogovora, a precizna lokacija prestanak svrhe. Nužan redigovan identitet komande procenjuje se prema preostaloj legitimnoj svrsi.","deletionTrigger":"Istek odgovarajućeg roka; uklanjanje ličnog payload-a pri brisanju naloga ili task-only sadržaja prema njegovoj svrsi.","exceptionRule":"Samo konkretan potreban dokaz ili ograničeni anti-replay identitet; lični sadržaj ne zadržava se zbog tehničke kompatibilnosti.","legalBasisReference":"R53 Politika privatnosti §§3–4,6; Brisanje naloga §§2–3; O-10."},{"code":"LEGAL_CONSENT","description":"Evidencija prihvatanja konkretnih verzija pravnih dokumenata po nalogu.","purpose":"Dokaz verzije i trenutka korisnikovog prihvatanja Uslova.","retentionPeriodText":"Evidencija prihvatanja Uslova 3 kalendarske godine od zatvaranja naloga.","deletionTrigger":"Zatvaranje naloga i istek roka evidencije.","exceptionRule":"Konkretna zakonska obaveza ili pravni zahtev u neophodnom obimu. Konfiguracija ne stvara prihvatanje umesto korisnika.","legalBasisReference":"R53 Politika privatnosti §§2–4,6; Brisanje naloga §3."},{"code":"MEDIA_OBJECTS","description":"Metapodaci i reference vlasničkih medija, snimci medija Dogovora i slanja fotografija/glasovnih i grupnih medija.","purpose":"Prikaz profila, priprema zadatka i komunikacija u saradnji.","retentionPeriodText":"Nezavršeni upload 24 sata; Dogovor fotografije i glas 1 godinu od završetka; profil dok je potreban; task-only datoteke slede odobrenu svrhu i rok zadatka. Pripremljene export kopije najviše 7 dana.","deletionTrigger":"Prestanak konkretne svrhe ili istek podtipnog roka uz stvarno brisanje Storage objekta.","exceptionRule":"Dokazane zajedničke reference i konkretan hold štite samo potreban sadržaj, uz ograničen pristup i preispitivanje.","legalBasisReference":"R53 Politika privatnosti §§2–4,6; Brisanje naloga §§2–3."},{"code":"NEED_PUBLIC","description":"Javni sadržaj i stanje zadataka, uslovi, revizije i potvrđene klasifikacije zadatka.","purpose":"Objava, pronalaženje saradnika i izvršenje korisničke namere.","retentionPeriodText":"Nacrti i istekli zadaci bez Dogovora 30 dana od završetka ili utvrđene neaktivnosti. Izvršivi O-10 adapter: 30 dana od serverskog terminalnog prelaza CANCELLED/EXPIRED, bez ijednog sadašnjeg ili istorijskog Dogovora.","deletionTrigger":"Serverski terminalni trenutak plus 30 dana; task-only precizna lokacija odmah pri prestanku svrhe.","exceptionRule":"Istorijski Dogovor, konkretan account/conversation hold, potrebna prijava ili dokazana shared referenca štite samo odgovarajući sadržaj.","legalBasisReference":"R53 Politika privatnosti §§2–4,6; Brisanje naloga §§2–3; O-09/O-10."},{"code":"NEED_SENSITIVE","description":"Privatna lokacija i detalji zadatka, geografski zapisi, dozvole pristupa i ovlašćeni lokacijski snimci.","purpose":"Konkretna saradnja uz ograničen pristup ovlašćenim učesnicima.","retentionPeriodText":"Precizna lokacija samo dok je neophodna za konkretnu saradnju ili drugu opravdanu svrhu. Ostale isključive task kopije slede odobreni rok odgovarajućeg zadatka.","deletionTrigger":"Prestanak konkretne svrhe za lokaciju; za ostali sadržaj odgovarajući task rok.","exceptionRule":"Samo konkretna potrebna pravna ili bezbednosna evidencija; ne produžavati lokaciju blanket 30-dnevnim rokom.","legalBasisReference":"R53 Politika privatnosti §§2–4,6; Brisanje naloga §§2–3; O-10."},{"code":"NOTIFICATION_DELIVERY","description":"Podešavanja obaveštenja, uređaji, dostave i pokušaji, relevantne prilike i pomoćna stanja distribucije/čitanja.","purpose":"Dostava događaja relevantnih za korisnikove zadatke i Dogovore.","retentionPeriodText":"Tehnički delivery zapisi 30 dana; isključivi task sadržaj prema roku zadatka. Identifikatori uređaja do opoziva, isteka ili kada više nisu potrebni.","deletionTrigger":"Istek odgovarajućeg roka ili opoziv/istek/prestanak potrebe za uređajem.","exceptionRule":"Konkretan hold primaoca ili potreban bezbednosni dokaz u ograničenom obimu; shared događaji procenjuju se prema svrsi.","legalBasisReference":"R53 Politika privatnosti §§2–4,6; Brisanje naloga §§2–3."},{"code":"PRESELECTION_QA","description":"Pitanja pre Dogovora, verzije odgovora i pripadajuće odluke.","purpose":"Razjašnjenje konkretnog zadatka pre Dogovora.","retentionPeriodText":"Pitanja koja nisu dovela do Dogovora 30 dana od završetka ili utvrđene neaktivnosti, prema vrsti podataka.","deletionTrigger":"Odgovarajući terminalni trenutak bez Dogovora i istek 30 dana; task-only lokacija pri prestanku svrhe.","exceptionRule":"Konkretan account/conversation hold ili potrebna prijava; ne briše se sadržaj drugog zadatka.","legalBasisReference":"R53 Politika privatnosti §§2–4,6; Brisanje naloga §§2–3; O-10."},{"code":"PROFILE_DATA","description":"Profili, potvrđene usluge, načini i područja rada, lični termini i izjave svojstva po kategoriji.","purpose":"Predstavljanje korisnika i njegovih potvrđenih sposobnosti.","retentionPeriodText":"Dok je nalog aktivan i podaci potrebni za tu svrhu; procena i uklanjanje nepotrebnih ličnih podataka pri zatvaranju naloga.","deletionTrigger":"Korisnikovo uklanjanje, prestanak svrhe ili zatvaranje naloga.","exceptionRule":"Prava drugih učesnika i konkretna potrebna evidencija samo u opravdanom obimu.","legalBasisReference":"R53 Politika privatnosti §§2–4,6; Brisanje naloga §§2–3."},{"code":"RESPONSES_SELECTION","description":"Prijave, verzije prijava, pregledani snimci prijave i izbor kandidata.","purpose":"Pronalaženje saradnika i potvrda nastanka Dogovora.","retentionPeriodText":"Prijave koje nisu dovele do Dogovora 30 dana od završetka ili utvrđene neaktivnosti. Sadržaj vezan za nastali Dogovor prati njegovu legitimnu svrhu i rok.","deletionTrigger":"Terminalni tok bez Dogovora i istek odgovarajućih 30 dana.","exceptionRule":"Istorijski Dogovor i konkretan hold stvarnog vlasnika prijave štite odgovarajući sadržaj, ne celu nepovezanu bazu.","legalBasisReference":"R53 Politika privatnosti §§2–4,6; Brisanje naloga §§2–3; O-10."}],"unsupportedPeriodicClasses":["ACCOUNT_IDENTITY","AGREEMENT_REVIEWS","AUDIT_SECURITY_LOGS","COMMAND_LEDGERS","MEDIA_OBJECTS","NEED_SENSITIVE","NOTIFICATION_DELIVERY","PRESELECTION_QA","PROFILE_DATA","RESPONSES_SELECTION"],"limitations":["Actual native850 capture supplies exact source and export projection; the capture alone is not a completed runtime qualification or hosted application.","Nine periodic datasets cover their named subtypes only. Remaining approved class obligations, cancelled Agreements and other media are not declared universally completed.","The fifteen legal rules, R53 document bytes, policy identity and owner authority are unchanged. No public launch date or new legal acceptance is created.","No provider/DPA/region fact, source attestation, readiness literal, legacy closure binding or Cron is created.","Before hosted publication, verify the exact target source and qualification. Independent source and erasure attestations remain required."],"configurationBaseCommit":"28de5f7e014b040c8394ec2122f59aa588273bd2","referenceSeed":{"path":"scripts/lab/final-runtime-20261211/activation/reference-forward.sql","sha256":"3a102498d4148f33efbd3a781e1ef0ac68c0e698b0e301a631a2429514b45124","sourceCommit":"1c6bfe7294ad5ba7d96a2d9cd02185cab97b654d","existingState":"EMPTY_OR_BYTE_EXACT_CANONICAL_15_ROWS_EXCLUDING_UPDATED_AT"},"partialPeriodicCoverage":{"AGREEMENT_MESSAGES":"Canonical COMPLETED content only; groups require every Agreement completed and a terminal Need. No cancelled-period inference.","AGREEMENT_CORE":"Three UTC calendar years from canonical COMPLETED; private terms and unnecessary copies minimized while justified receipts, ratings and shared purposes remain.","MEDIA_OBJECTS":"Unfinished PROCESSING/STAGED uploads after86400 seconds and previously approved completed Agreement media. READY unattached media is outside this adapter.","NOTIFICATION_DELIVERY":"Terminal PUSH transport only; minimal spent authorization identity remains. IN_APP business history is outside this technical subtype.","AUDIT_SECURITY_LOGS":"Settled export/retention operations after30 days; operator read-access and block events after90 days. Pending work, evidence, cases and command recovery remain protected."}},"source":{"schemaVersion":"USKOCI_R10_OPERATIONAL_CONFIGURATION_SOURCE_CONTRACT_V1","runtimeSourceCommit":"28de5f7e014b040c8394ec2122f59aa588273bd2","nativeCaptureArtifact":"native-source-capture.json","nativeCaptureSha256":"4ba9a70b20bf84ba27198b3f05aeaaa808a57b81c0fc6bcc0584b142d7975cd0","applicationRoutines":850,"applicationRelations":170,"bodyCensusSha256":"46f00c65feb8f11a710af69127045b4b014fa7ab03c4f23bc81c9ce17b187e1f","bodyCensusEncoding":"Sorted schema.name:md5(prosrc), joined by one LF, no trailing LF","projectionSha256":"43149b7cd6decd51e7b748bd9ddb4f7d42facf006655e076785d9f8004f1bd01","datasetCatalog":[{"key":"account","fields":["activeMode","city","createdAt","email","fullName","id","phone"],"dataClass":"ACCOUNT_IDENTITY","ownershipFilter":"t.id=REQUEST_ACCOUNT"},{"key":"profiles","fields":["bio","city","displayName","headline","id","kind","operatingCountryCode","skills","status","dispatchEligibleSince","dispatchClockSource"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"calendar","fields":["agreementId","endsAt","startsAt","state"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"needs","fields":["countryCode","description","endsAt","executionMode","id","requiredSlots","revision","startsAt","status","timezone","title"],"dataClass":"NEED_PUBLIC","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"needPrivate","fields":["accessNotes","exactAddress","latitude","longitude","needId","resolvedPoints"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"},{"key":"responses","fields":["coveredSlots","createdAt","id","kind","message","needId","needRevision","priceRsd","scopeNote","status","coreRetention"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownQuestions","fields":["createdAt","id","needId","question","status"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.asker_account_id=REQUEST_ACCOUNT"},{"key":"ownAnswers","fields":["answer","createdAt","id","questionId","version"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.answered_by_account_id=REQUEST_ACCOUNT"},{"key":"agreements","fields":["createdAt","currentVersion","id","needId","status","cancelledAt","coreRetention"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT or t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementMessages","fields":["agreementId","body","createdAt","id","agreementVersion","assetIds","voiceAssetId"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"consent","fields":["acceptedAt","id","privacySha256","privacyVersion","termsSha256","termsVersion"],"dataClass":"LEGAL_CONSENT","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"notifications","fields":["body","channel","createdAt","id","readAt","role","state","title"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.recipient_user_id=REQUEST_ACCOUNT"},{"key":"aiMessages","fields":["content","conversationId","createdAt","id","pinEventRevision","role"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"mediaMetadata","fields":["bytesIncluded","createdAt","name"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.bucket_id='profile-media' and split_part(t.name,'/',1)=REQUEST_ACCOUNT::text"},{"key":"exportRequests","fields":["completedAt","id","kind","requestedAt","status"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAudit","fields":["createdAt","entityId","entityType","eventType","id"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.actor_user_id=REQUEST_ACCOUNT"},{"key":"ownAgreementReviews","fields":["agreementId","createdAt","id","rating","tags","comment"],"dataClass":"AGREEMENT_REVIEWS","ownershipFilter":"t.reviewer_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"ownSafetyReports","fields":["agreementId","category","createdAt","id","narrative","needId","reason","status"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.reporter_account_id=REQUEST_ACCOUNT"},{"key":"ownBlocks","fields":["active","revision","targetAccountId","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.blocker_account_id=REQUEST_ACCOUNT"},{"key":"workerAiDrafts","fields":["conversationId","createdAt","profile","profileId","revision","safety","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiReviews","fields":["activate","conversationId","createdAt","id","profile","revision","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiReviews","fields":["conversationId","createdAt","draftId","draftRevision","id","privateFacts","publicFacts","responseDeadline"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiFacts","fields":["conversationId","facts","id"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"workerAiSaves","fields":["createdAt","reviewId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskReviewCommands","fields":["createdAt","needId","needRevision","reviewId","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaClassifications","fields":["createdAt","id","materiality","needId","needRevision","outcome","questionId","state","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaCommands","fields":["createdAt","questionId","status","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT"},{"key":"ownedMediaAssets","fields":["byteSize","bytesIncluded","conversationId","createdAt","height","id","profileId","scope","selected","state","width"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAdmission","fields":["admittedAt","retiredAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAllocations","fields":["allocatedMaximumMicrousd","createdAt","kind","measuredAudioBytes","measuredProviderCharge","measuredTranscriptChars","model","outputTokens","promptTokens","settledAt","settledMicrousd","settlementBasis","totalTokens","usageRecordedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureRequests","fields":["closedAt","id","preparedAt","requestedAt","revision","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureExecution","fields":["closedAt","requestId","requestedAt","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureActions","fields":["dispatchedAt","evidence","kind","state","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMessages","fields":["id","groupId","body","createdAt"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMemberships","fields":["groupId","agreementId","joinedAt","endedAt"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownLocationSnapshots","fields":["agreementId","agreementVersion","latitude","longitude","accuracyMeters","capturedAt","sharedAt"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and a.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownLocationCommands","fields":["agreementId","agreementVersion","kind","state","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"},{"key":"ownAcceptedTaskMedia","fields":["agreementId","agreementVersion","needId","needRevision","state","assets","capturedAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and a.requester_account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCases","fields":["id","caseNumber","channel","topic","title","desiredOutcome","context","status","revision","createdAt","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvents","fields":["id","caseId","sequence","kind","authorRole","body","decisionId","appealId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportDecisions","fields":["id","caseId","caseRevision","outcome","reasonCode","explanation","effect","evidenceIds","priorDecisionId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportAppeals","fields":["id","caseId","decisionId","status","decisionResultId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvidence","fields":["id","caseId","eventId","reference","createdAt","bytesIncluded"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.submitted_by_account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCommands","fields":["kind","state","caseId","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportReadMarkers","fields":["caseId","sequence","updatedAt"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementPhotos","fields":["id","agreementId","agreementVersion","messageId","state","width","height","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownErasureSteps","fields":["generation","ordinal","state","rowsChanged","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementVoice","fields":["id","agreementId","agreementVersion","messageId","state","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taxonomyAdmissions","fields":["id","request_key","purpose","source_review_id","plan","status","result","approved_at","committed_at","created_at"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.owner_account_id=$1"},{"key":"taxonomyCapabilities","fields":["category_id","confirmed_at","allow_related_offers","excluded","origin","updated_at"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.worker_account_id=$1"},{"key":"taxonomyRelatedConsent","fields":["source_category_id","target_category_id","explicitly_confirmed_at","relationship_version"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.worker_account_id=$1"},{"key":"taxonomyReviewedBatches","fields":["id","request_key","purpose","source_review_id","plans","catalog_version","result","committed_at"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.owner_account_id=$1"},{"key":"taxonomyServiceModes","fields":["category_id","execution_scope","source_review_id","source_request_key","confirmed_at","active","handoff"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.worker_account_id=$1"},{"key":"taxonomyTaskBindings","fields":["request_key","source_review_id","need_id","need_revision","category_id","catalog_version","result","bound_at"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.owner_account_id=$1"},{"key":"taxonomyTaskSkills","fields":["need_id","need_revision","category_id"],"dataClass":"NEED_PUBLIC","ownershipFilter":"t.need_id in(select id from public.needs where requester_account_id=$1)"},{"key":"taxonomyTaskSnapshots","fields":["need_id","need_revision","category_id","catalog_version","reviewed_by_requester","source","classification_state","original_category","created_at"],"dataClass":"NEED_PUBLIC","ownershipFilter":"t.need_id in(select id from public.needs where requester_account_id=$1)"},{"key":"taxonomyTurnProposals","fields":["id","purpose","conversation_id","client_request_id","turn_id","proposals","catalog_version","catalog_resolution","created_at"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=$1"},{"key":"taxonomyWorkerBindings","fields":["request_key","source_review_id","profile_id","catalog_version","result","bound_at"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.owner_account_id=$1"},{"key":"workerModeConsent","fields":["worker_profile_id","modes","consent_source","confirmed_at","updated_at"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.worker_account_id=$1"},{"key":"needRequirements","fields":["needId","criticalConditions","handoff"],"dataClass":"NEED_PUBLIC","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementPersonalPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"},{"key":"ownClassificationHints","fields":["conversationId","draftRevision","service","mode","ambiguityPrompt","reason","createdAt","consumedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownTaskPreEvaluations","fields":["reviewId","state","outcome","createdAt","settledAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownResponseDeclines","fields":["responseId","responseVersion","status","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"ownLocationMigrationPreimage","fields":["needId","capturedAt","confirmedAt","points"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT; points only when confirmedByAccountId=REQUEST_ACCOUNT"},{"key":"ownRetentionCursor","fields":["abandonedAt","conversationId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.scope_id=REQUEST_ACCOUNT and scope is not global"},{"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownApplicationCapacitySnapshots","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt","categoryId"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"r.worker_account_id=REQUEST_ACCOUNT"},{"key":"aiPinPending","fields":["conversationId","locationRevision","changedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"aiPinResults","fields":["conversationId","locationRevision","assistantMessage","title","description","createdAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMedia","fields":["id","groupId","messageId","kind","state","width","height","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"dispatchMatchingFacts","fields":["revision","sourceKind","entityKey","recordedAt","deleted","payload"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.owner_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnPublications","fields":["needId","needRevision","publishedAt","audienceCompletedAt","distributionCompletedAt","stoppedAt","memberCount"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnMemberships","fields":["needId","needRevision","recordedAt","checkedAt","outcome","reasonCodes"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownRetentionJobs","fields":["id","needId","conversationId","agreementId","groupId","mediaAssetId","dataset","phase","status","dueAt","lastCode","createdAt","updatedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownRetentionStorageActions","fields":["id","jobId","assetId","state","createdAt","firstDispatchedAt","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}],"closureCatalog":[{"relations":["public.app_accounts"],"data_class":"ACCOUNT_IDENTITY"},{"relations":["public.agreements","public.agreement_versions","public.agreement_change_proposals","public.agreement_execution","private.connection_activations","private.group_conversations_v5","private.group_memberships_v5"],"data_class":"AGREEMENT_CORE"},{"relations":["public.agreement_messages","private.group_messages_v5","private.group_message_visibility_v5","public.agreement_invalidations_v1"],"data_class":"AGREEMENT_MESSAGES"},{"relations":["private.agreement_reviews","private.agreement_review_comments_v1"],"data_class":"AGREEMENT_REVIEWS"},{"relations":["public.ai_conversations","public.ai_messages","public.ai_structured_facts","public.ai_action_proposals","private.ai_task_reviews","private.worker_ai_sessions","private.worker_ai_turns","private.worker_ai_reviews","private.work_taxonomy_gemini_turn_hints_v1","private.classification_turn_hints","private.ai_task_review_pre_evaluations","private.ai_confirmed_pin_pending","private.ai_confirmed_pin_results"],"data_class":"AI_VOLATILE"},{"relations":["private.marketplace_audit_log","public.user_activity_events","private.account_blocks","private.safety_reports","private.retention_holds","private.retention_jobs","private.ai_test_accounts_v5","private.ai_test_reservations_v5","private.support_cases_v5","private.support_events_v5","private.support_decisions_v5","private.support_appeals_v5","private.support_evidence_v5","private.support_operator_grants_v5","private.support_operator_audit_v5","private.ai_test_usage_v5","private.account_lineage_v5","private.account_lineage_events_v5"],"data_class":"AUDIT_SECURITY_LOGS"},{"relations":["private.need_draft_save_commands","private.need_edit_commands","private.need_publish_commands","private.need_publication_decisions","private.response_submit_commands","private.response_withdraw_commands","private.response_revision_resolution_commands","private.selection_commands","private.remaining_search_close_commands","private.requester_identity_commands","private.preselection_qa_commands","private.ai_need_open_commands","private.ai_need_turn_commands","private.ai_task_review_commands","private.worker_ai_saves","private.account_block_commands","private.account_closure_requests","private.account_closure_commands","public.data_export_requests","private.data_export_artifacts","private.closure_executions_v5","private.closure_actions_v5","private.closure_start_commands_v5","private.qa_ai_commands","private.agreement_location_commands","private.support_commands_v5","private.support_grant_commands_v5","private.closure_redaction_certificate_v5","private.closure_redaction_steps_v5","private.closure_scope_sources_v5","private.work_taxonomy_admissions_v1","private.work_taxonomy_review_batches_v1","private.work_taxonomy_need_bindings_v1","private.work_taxonomy_worker_bindings_v1","private.response_decline_commands","private.retention_scan_cursors","private.retention_storage_actions"],"data_class":"COMMAND_LEDGERS"},{"relations":["public.account_legal_acceptance_events"],"data_class":"LEGAL_CONSENT"},{"relations":["private.owned_media_assets","private.agreement_media_snapshots_v5","private.media_evidence_refs_v5","private.media_evidence_gaps_v5","private.agreement_photo_uploads_v5","private.agreement_voice_uploads_v1","private.group_media_uploads_v5"],"data_class":"MEDIA_OBJECTS"},{"relations":["public.needs","public.need_requirement_details","private.need_revision_events","private.need_fact_registry","private.work_taxonomy_need_skills","private.work_taxonomy_need_snapshots"],"data_class":"NEED_PUBLIC"},{"relations":["public.need_sensitive","public.need_geography","public.access_grants","private.agreement_location_points","private.geo_privacy_20261121_preimage"],"data_class":"NEED_SENSITIVE"},{"relations":["public.notification_preferences","public.notification_deliveries","public.notification_push_devices","public.notification_push_attempts","public.opportunity_deliveries","public.dispatch_rounds","private.dispatch_schedule","private.support_read_markers_v5"],"data_class":"NOTIFICATION_DELIVERY"},{"relations":["private.preselection_qa_questions","private.preselection_qa_answer_versions","private.preselection_qa_materiality_decisions","private.preselection_qa_policy_decisions"],"data_class":"PRESELECTION_QA"},{"relations":["public.app_profiles","public.worker_match_preferences","private.worker_calendar_events","private.worker_calendar_serialization","private.work_taxonomy_related_acceptances","private.taxonomy_confirmed_worker_modes_v1","private.work_taxonomy_worker_capabilities","private.worker_execution_mode_choices","private.agreement_personal_periods","private.provider_capacity_declarations_v1"],"data_class":"PROFILE_DATA"},{"relations":["public.marketplace_responses","public.marketplace_response_versions","private.response_application_snapshots","public.need_selections"],"data_class":"RESPONSES_SELECTION"}],"routines":[{"signature":"private.audit_marketplace(uuid,text,text,uuid,integer,jsonb)","identityArguments":"p_actor uuid, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer, p_detail jsonb","bodyMd5":"ef33e1d34afb1507071c47253a13c9b2","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"v","language":"sql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"555b1b46645a06027ce6db2072ac93a38c75606a67711788e361413b59a06df1"},{"signature":"private.closure_binding_v5()","identityArguments":"","bodyMd5":"4c0b3152eeb1a42441eb534554ab6355","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"plpgsql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"1de994a7a0d61a32cc02f1c6723709dff8d217cf394180ddc55703a7bb1c06c1"},{"signature":"private.closure_erasure_binding_v5()","identityArguments":"","bodyMd5":"d6d7e7f6f108fff45a4df5126949fa04","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"plpgsql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"cc883e238325026a6992db82d38db1c463c2268c1c20da879fc373266720ff84"},{"signature":"private.data_export_dataset_catalog()","identityArguments":"","bodyMd5":"b7cfb4c779e54b709cab155c23f41b98","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"i","language":"sql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"f94e63796d0d0045732fd03929c76cc77cc3a5bec5356a4ef222b23906a7b7cc"},{"signature":"private.data_export_policy_binding()","identityArguments":"","bodyMd5":"c7db43a70eb279ce95b09d75088f6d19","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"plpgsql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"605d4ffbf0f7a8479324e0111c78fcdb33cc046f35708043d9119ce54fdbe7eb"},{"signature":"private.data_export_projection_sha_v5()","identityArguments":"","bodyMd5":"b4c0e954204449333f77a2dbe7e1652c","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"sql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"fdcfafa9bf946da41bb591ece7a99535037e8493bdece93c7bb0947a2980d263"},{"signature":"private.retention_agreement_binding()","identityArguments":"","bodyMd5":"89094033bdf1ac91c414cbec5d578759","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"plpgsql","config":["search_path=pg_catalog","TimeZone=UTC"],"aclText":"{postgres=X/postgres}","definitionSha256":"5314ad99edd552a17f59ae4221e07a2d0cba4429097115c3bc203789ee79e34e"},{"signature":"private.retention_ai_source_ready()","identityArguments":"","bodyMd5":"543dda20f1b4ac4cb607be2397a01261","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"sql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"33ecfd3397a952acb31bdb75a7a3202f1baddbdd662face912d69d4a51d7dd24"},{"signature":"private.retention_core_binding()","identityArguments":"","bodyMd5":"a7f45f59212e6d661f848d4d11b4aa81","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"plpgsql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"0c23bf33e6a58d44b4d4af00835b54689489378aa32745b1cd0b47eea0bd82df"},{"signature":"private.retention_execution_binding()","identityArguments":"","bodyMd5":"49d0f809eb8b93dfce938af937c22684","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"plpgsql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"5174efd74ae23b441b9c7459ab645df0e11a6ed97b9b52f7288b6204d12a067f"},{"signature":"private.retention_legal_consent_binding()","identityArguments":"","bodyMd5":"c64166596a4e6e7379d0087c462a3018","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"plpgsql","config":["search_path=pg_catalog","TimeZone=UTC"],"aclText":"{postgres=X/postgres}","definitionSha256":"27340ede711cf28fd6e510eaf90bd8e036bbe8d48540d1cef30b5b82a419116c"},{"signature":"private.retention_need_binding()","identityArguments":"","bodyMd5":"f176193b2af6ea5d470281e2f7e7dcaf","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"plpgsql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"711cd3f2b593771b1ebe28cd3e1cda6bd825b8987860034ee3ff8047f430210e"},{"signature":"private.retention_operational_binding(text)","identityArguments":"p_dataset text","bodyMd5":"6d3b11acf885ec4bab86c1c5e46894d2","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"plpgsql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"a5793450f977d29ae4dd2a035b9fe0dfaf1a51e52540f229e42cd8d5e40b7bc5"},{"signature":"private.retention_upload_binding()","identityArguments":"","bodyMd5":"312ad18f18358da3702e1319bd7c7f26","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"plpgsql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres}","definitionSha256":"2db99b506d736091ee804d8146a919dbb0024fe7d8b027f4652f9acd3913be30"},{"signature":"public.rpc_request_data_export(text)","identityArguments":"p_client_request_id text","bodyMd5":"1276797dea9502ea261e2dead96ba9ff","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"v","language":"plpgsql","config":["search_path=pg_catalog"],"aclText":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","definitionSha256":"53b3fcf22e3731e4c943a52ab28f18082b3ca0313907b33e6d3d5a9c7ad85de8"}],"extraction":{"kind":"ACTUAL_NATIVE_PG17_CONFIGURATION_CAPTURE","serverVersionNum":170012,"every850BodyMatchesReviewedSource":true,"all15PinsCaptured":true,"all12BindingsNull":true,"sourceReadiness":false,"sourceAttestationRows":0,"erasureAttestationRows":0,"qualifiedNativeRunNotInferred":true,"hostedCalls":0}},"classes":[{"code":"ACCOUNT_IDENTITY","description":"Identitet naloga i stanje povezano sa autentifikacijom; kanonski vlasnik podataka je app_accounts.","required":true,"active":true},{"code":"AGREEMENT_CORE","description":"Dogovori i njihove verzije, predlozi izmena, izvršavanje, potvrde povezivanja i članstvo u grupama.","required":true,"active":true},{"code":"AGREEMENT_MESSAGES","description":"Privatne poruke Dogovora i grupa, vidljivost poruka i relevantni događaji promena Dogovora.","required":true,"active":true},{"code":"AGREEMENT_REVIEWS","description":"Bilateralne ocene završenih Dogovora i povezani komentari/reputacija.","required":true,"active":true},{"code":"AI_VOLATILE","description":"AI razgovori, poruke, strukturisane činjenice, predlozi, pregledi i privremeni rezultati potvrđenih lokacija.","required":true,"active":true},{"code":"AUDIT_SECURITY_LOGS","description":"Tehnički i bezbednosni tragovi, evidencija zloupotreba, predmeti podrške/dokazi, postojeća evidencija AI potrošnje i porekla naloga.","required":true,"active":true},{"code":"COMMAND_LEDGERS","description":"Serverove potvrde idempotentnih radnji i oporavka, uključujući zahteve izvoza i zatvaranja naloga; bez jedinstvenog izvedenog roka.","required":true,"active":true},{"code":"LEGAL_CONSENT","description":"Evidencija prihvatanja konkretnih verzija pravnih dokumenata po nalogu.","required":true,"active":true},{"code":"MEDIA_OBJECTS","description":"Metapodaci i reference vlasničkih medija, snimci medija Dogovora i slanja fotografija/glasovnih i grupnih medija.","required":true,"active":true},{"code":"NEED_PUBLIC","description":"Javni sadržaj i stanje zadataka, uslovi, revizije i potvrđene klasifikacije zadatka.","required":true,"active":true},{"code":"NEED_SENSITIVE","description":"Privatna lokacija i detalji zadatka, geografski zapisi, dozvole pristupa i ovlašćeni lokacijski snimci.","required":true,"active":true},{"code":"NOTIFICATION_DELIVERY","description":"Podešavanja obaveštenja, uređaji, dostave i pokušaji, relevantne prilike i pomoćna stanja distribucije/čitanja.","required":true,"active":true},{"code":"PRESELECTION_QA","description":"Pitanja pre Dogovora, verzije odgovora i pripadajuće odluke.","required":true,"active":true},{"code":"PROFILE_DATA","description":"Profili, potvrđene usluge, načini i područja rada, lični termini i izjave svojstva po kategoriji.","required":true,"active":true},{"code":"RESPONSES_SELECTION","description":"Prijave, verzije prijava, pregledani snimci prijave i izbor kandidata.","required":true,"active":true}],"inputSha256":"be6dad03644e7c7d885fdf6d471bbc12f77aef9c7d8a57766015f175591cf09d"}$r10_input$::jsonb;
 p jsonb := input->'policy'; s jsonb := input->'source';
 item jsonb; actual jsonb; metadata jsonb; policy_row private.retention_policy_sets;
 before_state jsonb; after_state jsonb; inventory_before jsonb;
 retention jsonb; delivery jsonb; privacy jsonb;
 audit_detail jsonb; observed_count bigint;
BEGIN

 IF current_user IS DISTINCT FROM 'postgres' OR current_database() IS DISTINCT FROM 'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR to_regclass('uskoci_lab.environment_marker') IS NULL
 THEN RAISE EXCEPTION 'R10_CONFIG_WRONG_TARGET'; END IF;
 IF (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'R10_CONFIG_WRONG_TARGET'; END IF;

 IF (SELECT count(*) FROM pg_proc f JOIN pg_namespace n ON n.oid=f.pronamespace
  WHERE n.nspname IN ('public','private','rls_private'))<>850
 OR (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN ('public','private','rls_private') AND c.relkind IN ('r','p','v','m','S','f'))<>170
 THEN RAISE EXCEPTION 'R10_CONFIG_SOURCE_CENSUS_DRIFT'; END IF;
 IF (SELECT encode(extensions.digest(convert_to(string_agg(n.nspname||'.'||f.proname||':'||md5(f.prosrc),E'\n'
  ORDER BY n.nspname||'.'||f.proname||':'||md5(f.prosrc)),'UTF8'),'sha256'),'hex')
  FROM pg_proc f JOIN pg_namespace n ON n.oid=f.pronamespace
  WHERE n.nspname IN ('public','private','rls_private')) IS DISTINCT FROM s->>'bodyCensusSha256'
 THEN RAISE EXCEPTION 'R10_CONFIG_BODY_CENSUS_DRIFT'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(s->'routines') LOOP
  SELECT jsonb_build_object('signature',item->>'signature',
   'identityArguments',pg_get_function_identity_arguments(f.oid),
   'definitionSha256',encode(extensions.digest(convert_to(pg_get_functiondef(f.oid),'UTF8'),'sha256'),'hex'),
   'bodyMd5',md5(f.prosrc),'owner',pg_get_userbyid(f.proowner),
   'securityDefiner',f.prosecdef,'strict',f.proisstrict,'volatility',f.provolatile,
   'language',l.lanname,'config',to_jsonb(f.proconfig),'aclText',f.proacl::text)
   INTO actual FROM pg_proc f JOIN pg_language l ON l.oid=f.prolang
   WHERE f.oid=to_regprocedure(item->>'signature');
  IF actual IS DISTINCT FROM item THEN RAISE EXCEPTION 'R10_CONFIG_FUNCTION_METADATA_DRIFT' USING DETAIL=item->>'signature'; END IF;
 END LOOP;
 IF private.data_export_projection_sha_v5() IS DISTINCT FROM s->>'projectionSha256'
 OR private.data_export_dataset_catalog() IS DISTINCT FROM s->'datasetCatalog'
 OR (SELECT jsonb_agg(to_jsonb(c) ORDER BY data_class) FROM private.closure_dataset_catalog_v5 c)
   IS DISTINCT FROM s->'closureCatalog'
 THEN RAISE EXCEPTION 'R10_CONFIG_CATALOG_DRIFT'; END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 THEN RAISE EXCEPTION 'R10_CONFIG_SOURCE_ATTESTATION_MUST_REMAIN_UNBOUND'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(p->'documents') LOOP
  IF NOT EXISTS(SELECT 1 FROM private.legal_document_versions d
    WHERE d.id=(item->>'id')::uuid AND d.document_kind=item->>'documentKind'
    AND d.version_label=item->>'versionLabel' AND d.content_sha256=item->>'contentSha256'
    AND d.public_url=item->>'publicUrl' AND d.is_active AND d.retired_at IS NULL
    AND d.published_at<=statement_timestamp() AND d.effective_at<=statement_timestamp())
  THEN RAISE EXCEPTION 'R10_CONFIG_APPROVED_LEGAL_SOURCE_REQUIRED'; END IF;
 END LOOP;
 IF (SELECT count(*) FROM private.legal_document_versions WHERE is_active AND retired_at IS NULL)<>2
 THEN RAISE EXCEPTION 'R10_CONFIG_LEGAL_ACTIVE_SET_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class c WHERE c.oid='private.retention_data_classes'::regclass
   AND c.relkind='r' AND NOT c.relispartition AND c.relrowsecurity AND c.relforcerowsecurity
   AND pg_get_userbyid(c.relowner)='postgres' AND c.relacl::text='{postgres=arwdDxtm/postgres}')
 OR EXISTS(SELECT 1 FROM pg_inherits WHERE inhparent='private.retention_data_classes'::regclass
   OR inhrelid='private.retention_data_classes'::regclass)
 OR EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='private.retention_data_classes'::regclass AND NOT tgisinternal)
 OR (SELECT array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text ORDER BY attnum)
   FROM pg_attribute WHERE attrelid='private.retention_data_classes'::regclass AND attnum>0 AND NOT attisdropped)
   IS DISTINCT FROM ARRAY['code:text:true','description:text:true','required:boolean:true','active:boolean:true','updated_at:timestamp with time zone:true']::text[]
 THEN RAISE EXCEPTION 'R10_CONFIG_REFERENCE_TABLE_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM private.retention_data_classes)
 AND (SELECT jsonb_agg(to_jsonb(c)-'updated_at' ORDER BY code) FROM private.retention_data_classes c)
   IS DISTINCT FROM input->'classes'
 THEN RAISE EXCEPTION 'R10_CONFIG_REFERENCE_INVENTORY_DRIFT'; END IF;

 SELECT value INTO privacy FROM jsonb_array_elements(p->'documents') WHERE value->>'documentKind'='PRIVACY';
 retention:=p->'execution'->'ai'||jsonb_build_object(
   'privacyDocumentId',privacy->>'id','privacyContentSha256',privacy->>'contentSha256',
   'needTerminal',p->'execution'->'needTerminal',
   'legalConsent',p->'execution'->'legalConsent',
   'agreementMessages',p->'execution'->'agreementMessages',
   'unfinishedUpload',p->'execution'->'unfinishedUpload',
   'agreementCore',p->'execution'->'agreementCore',
   'technicalLogs',p->'execution'->'technicalLogs',
   'notificationTechnical',p->'execution'->'notificationTechnical',
   'securityLogs',p->'execution'->'securityLogs');
 retention:=retention||jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(retention::text,'UTF8'),'sha256'),'hex'));
 delivery:=p->'execution'->'export'||jsonb_build_object(
   'privacyDocumentId',privacy->>'id','privacyContentSha256',privacy->>'contentSha256',
   'datasets',(SELECT jsonb_agg(jsonb_build_object('key',x->>'key','mode','INCLUDE','fields',x->'fields') ORDER BY x->>'key')
    FROM jsonb_array_elements(s->'datasetCatalog') x));
 delivery:=delivery||jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(delivery::text,'UTF8'),'sha256'),'hex'));

 SELECT * INTO policy_row FROM private.retention_policy_sets WHERE id=(p->>'policyId')::uuid;
 IF NOT FOUND OR (SELECT count(*) FROM private.retention_policy_sets)<>1
 OR policy_row.policy_version IS DISTINCT FROM p->>'policyVersion'
 OR policy_row.counsel_reference IS DISTINCT FROM p->>'counselReference'
 OR policy_row.export_delivery IS DISTINCT FROM delivery
 OR policy_row.retention_execution IS DISTINCT FROM retention
 OR policy_row.account_closure_execution IS NOT NULL
 OR policy_row.effective_at>statement_timestamp() OR policy_row.published_at>statement_timestamp()
 OR (SELECT count(*) FROM private.retention_policy_rules)<>15
 OR (SELECT count(*) FROM private.retention_data_classes)<>15
 THEN RAISE EXCEPTION 'R10_CONFIG_POLICY_DRIFT'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(p->'rules') LOOP
  IF NOT EXISTS(SELECT 1 FROM private.retention_policy_rules r
   WHERE r.policy_id=policy_row.id AND r.data_class=item->>'code'
   AND r.purpose=item->>'purpose' AND r.retention_period_text=item->>'retentionPeriodText'
   AND r.deletion_trigger=item->>'deletionTrigger' AND r.exception_rule=item->>'exceptionRule'
   AND r.legal_basis_reference=item->>'legalBasisReference')
  THEN RAISE EXCEPTION 'R10_CONFIG_RULE_DRIFT'; END IF;
 END LOOP;

 IF policy_row.retired_at IS NOT NULL
 OR private.data_export_policy_binding() IS NULL OR private.retention_execution_binding() IS NULL
 OR private.retention_need_binding() IS NULL OR private.retention_legal_consent_binding() IS NULL
 OR private.retention_agreement_binding() IS NULL
 OR private.retention_upload_binding() IS NULL OR private.retention_core_binding() IS NULL
 OR private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NULL
 OR private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NULL
 OR private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'R10_CONFIG_BINDING_STATE_DRIFT'; END IF;

 audit_detail:=jsonb_build_object('policyVersion',p->>'policyVersion','inputSha256',input->>'inputSha256','sourceCommit',p->>'sourceCommit','coveredDataClasses',15,'sourceAttested',false);
 IF (SELECT count(*) FROM private.marketplace_audit_log WHERE entity_id=policy_row.id AND event_type='RETENTION_POLICY_PUBLISHED')<>1
 OR NOT EXISTS(SELECT 1 FROM private.marketplace_audit_log WHERE entity_id=policy_row.id
   AND event_type='RETENTION_POLICY_PUBLISHED' AND entity_type='SYSTEM' AND actor_user_id IS NULL
   AND entity_version IS NULL AND detail=audit_detail)
 THEN RAISE EXCEPTION 'R10_CONFIG_PUBLICATION_AUDIT_MISSING'; END IF;
END $r10_config$;
DO $catalog$ DECLARE actual jsonb;observed jsonb;expected jsonb;entry record;BEGIN
WITH app_namespaces AS MATERIALIZED (
  SELECT oid, nspname FROM pg_namespace
  WHERE nspname IN ('public', 'private', 'rls_private')
), app_relations AS MATERIALIZED (
  SELECT c.*, n.nspname
  FROM pg_class c JOIN app_namespaces n ON n.oid = c.relnamespace
  WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S', 'c')
), managed_relations AS MATERIALIZED (
  SELECT c.*, n.nspname
  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE (n.nspname = 'auth' AND c.relname IN
    ('users', 'identities', 'sessions', 'refresh_tokens'))
    OR (n.nspname = 'storage' AND c.relname = 'objects')
    OR (n.nspname = 'realtime' AND c.relname = 'messages')
), target_relations AS MATERIALIZED (
  SELECT * FROM app_relations UNION ALL SELECT * FROM managed_relations
), relation_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS name, c.relkind AS kind,
    pg_get_userbyid(c.relowner) AS owner, c.relacl::text AS acl,
    c.relrowsecurity AS rls, c.relforcerowsecurity AS force_rls,
    c.relpersistence AS persistence, c.relispartition AS is_partition,
    c.relreplident AS replica_identity, c.reloptions AS options,
    am.amname AS access_method,
    (SELECT spcname FROM pg_tablespace WHERE oid = c.reltablespace) AS tablespace,
    (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'position', a.attnum, 'name', a.attname,
      'type', format_type(a.atttypid, a.atttypmod),
      'not_null', a.attnotnull, 'identity', a.attidentity,
      'generated', a.attgenerated, 'acl', a.attacl::text,
      'collation', CASE WHEN a.attcollation = 0 THEN NULL
        ELSE a.attcollation::regcollation::text END,
      'storage', a.attstorage, 'compression', a.attcompression,
      'default_or_generated', pg_get_expr(d.adbin, d.adrelid, true)
    ) ORDER BY a.attnum), '[]'::jsonb)
      FROM pg_attribute a LEFT JOIN pg_attrdef d
        ON d.adrelid = a.attrelid AND d.adnum = a.attnum
      WHERE a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped) AS columns,
    (SELECT coalesce(jsonb_agg(a.attnum ORDER BY a.attnum), '[]'::jsonb)
      FROM pg_attribute a WHERE a.attrelid = c.oid
        AND a.attnum > 0 AND a.attisdropped) AS dropped_column_positions
  FROM target_relations c LEFT JOIN pg_am am ON am.oid = c.relam
), function_rows AS MATERIALIZED (
  SELECT n.nspname AS schema, p.proname AS name,
    pg_get_function_identity_arguments(p.oid) AS identity_arguments,
    pg_get_function_result(p.oid) AS returns, p.prokind AS kind,
    l.lanname AS language, pg_get_userbyid(p.proowner) AS owner,
    p.prosecdef AS security_definer, p.provolatile AS volatility,
    p.proisstrict AS strict, p.proparallel AS parallel,
    p.proleakproof AS leakproof, p.proretset AS returns_set,
    p.procost AS cost, p.prorows AS rows, p.proconfig AS settings,
    p.proacl::text AS acl, p.pronargdefaults AS default_argument_count,
    md5(pg_get_function_arguments(p.oid)) AS pinned_arguments_md5,
    md5(p.prosrc) AS body_md5, length(p.prosrc) AS body_chars,
    md5(pg_get_functiondef(p.oid)) AS pinned_definition_md5,
    CASE WHEN p.prosupport = 0 THEN NULL
      ELSE p.prosupport::regprocedure::text END AS support_function,
    (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'role', r.rolname, 'execute', has_function_privilege(r.oid, p.oid, 'EXECUTE'),
      'schema_usage', has_schema_privilege(r.oid, n.oid, 'USAGE')
    ) ORDER BY r.rolname), '[]'::jsonb)
      FROM pg_roles r WHERE r.rolname IN
        ('anon', 'authenticated', 'authenticator', 'service_role')) AS effective_access
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    JOIN pg_language l ON l.oid = p.prolang
  WHERE (n.nspname IN ('public', 'private', 'rls_private')
    OR (n.nspname = 'auth' AND p.proname IN ('uid', 'jwt', 'role', 'email')))
    AND p.prokind IN ('f', 'p')
), constraint_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, co.conname AS name,
    co.contype AS kind, co.condeferrable AS deferrable,
    co.condeferred AS initially_deferred, co.convalidated AS validated,
    co.connoinherit AS no_inherit,
    pg_get_constraintdef(co.oid, true) AS definition
  FROM pg_constraint co JOIN target_relations c ON c.oid = co.conrelid
), index_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, x.relname AS name,
    pg_get_indexdef(i.indexrelid) AS definition, x.reloptions AS options,
    i.indisunique AS is_unique, i.indisprimary AS is_primary,
    i.indisexclusion AS is_exclusion, i.indnullsnotdistinct AS nulls_not_distinct,
    i.indisvalid AS valid, i.indisready AS ready, i.indislive AS live,
    i.indimmediate AS immediate, i.indisreplident AS replica_identity,
    (SELECT coalesce(jsonb_agg(co.conname ORDER BY co.conname), '[]'::jsonb)
      FROM pg_constraint co WHERE co.conindid = i.indexrelid
        AND co.conrelid = c.oid AND co.contype IN ('p', 'u', 'x')) AS constraints
  FROM pg_index i JOIN target_relations c ON c.oid = i.indrelid
    JOIN pg_class x ON x.oid = i.indexrelid
), policy_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, p.polname AS name,
    p.polcmd AS command, p.polpermissive AS permissive,
    (SELECT jsonb_agg(CASE WHEN r = 0 THEN 'PUBLIC'
      ELSE pg_get_userbyid(r) END ORDER BY CASE WHEN r = 0 THEN 'PUBLIC'
      ELSE pg_get_userbyid(r) END) FROM unnest(p.polroles) r) AS roles,
    pg_get_expr(p.polqual, p.polrelid, true) AS using_expression,
    pg_get_expr(p.polwithcheck, p.polrelid, true) AS with_check_expression
  FROM pg_policy p JOIN target_relations c ON c.oid = p.polrelid
), trigger_rows AS MATERIALIZED (
  SELECT n.nspname AS schema, c.relname AS relation, t.tgname AS name,
    pg_get_triggerdef(t.oid, true) AS definition, t.tgenabled AS enabled,
    t.tgfoid::regprocedure::text AS function_signature,
    t.tgdeferrable AS deferrable, t.tginitdeferred AS initially_deferred
  FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    JOIN pg_proc f ON f.oid = t.tgfoid
    JOIN pg_namespace fn ON fn.oid = f.pronamespace
  WHERE NOT t.tgisinternal AND (c.oid IN (SELECT oid FROM target_relations)
    OR fn.nspname IN ('public', 'private', 'rls_private'))
), schema_rows AS MATERIALIZED (
  SELECT nspname AS name, pg_get_userbyid(nspowner) AS owner, nspacl::text AS acl
  FROM pg_namespace WHERE nspname IN ('public', 'private', 'rls_private',
    'auth', 'storage', 'realtime', 'extensions', 'graphql_public')
), membership_rows AS MATERIALIZED (
  SELECT pg_get_userbyid(m.roleid) AS role, pg_get_userbyid(m.member) AS member,
    pg_get_userbyid(m.grantor) AS grantor, m.admin_option,
    m.inherit_option, m.set_option
  FROM pg_auth_members m
), default_acl_rows AS MATERIALIZED (
  SELECT pg_get_userbyid(d.defaclrole) AS owner,
    CASE WHEN d.defaclnamespace = 0 THEN NULL
      ELSE d.defaclnamespace::regnamespace::text END AS schema,
    d.defaclobjtype AS kind, d.defaclacl::text AS acl
  FROM pg_default_acl d
), safe_setting_rows AS MATERIALIZED (
  SELECT CASE WHEN s.setdatabase = 0 THEN NULL
      ELSE (SELECT datname FROM pg_database WHERE oid = s.setdatabase) END AS database,
    CASE WHEN s.setrole = 0 THEN NULL ELSE pg_get_userbyid(s.setrole) END AS role,
    x.setting
  FROM pg_db_role_setting s CROSS JOIN LATERAL unnest(s.setconfig) x(setting)
  WHERE split_part(x.setting, '=', 1) IN ('search_path', 'pgrst.db_schemas',
    'pgrst.db_extra_search_path', 'pgrst.db_pre_request', 'pgrst.db_root_spec',
    'statement_timeout', 'idle_in_transaction_session_timeout', 'lock_timeout',
    'default_transaction_read_only')
), catalog_sections AS (
  SELECT 'application_relations' AS name,
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name), '[]'::jsonb) AS items
    FROM relation_rows r WHERE schema IN ('public', 'private', 'rls_private')
  UNION ALL SELECT 'managed_relation_contract',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name), '[]'::jsonb)
    FROM relation_rows r WHERE schema IN ('auth', 'storage', 'realtime')
  UNION ALL SELECT 'constraints',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM constraint_rows r
  UNION ALL SELECT 'indexes',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM index_rows r
  UNION ALL SELECT 'policies',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM policy_rows r
  UNION ALL SELECT 'triggers',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM trigger_rows r
  UNION ALL SELECT 'function_inventory',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name, identity_arguments), '[]'::jsonb) FROM function_rows r
  UNION ALL SELECT 'schemas',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb) FROM schema_rows r
  UNION ALL SELECT 'memberships',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY role, member, grantor), '[]'::jsonb) FROM membership_rows r
  UNION ALL SELECT 'default_acl',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY owner, schema, kind), '[]'::jsonb) FROM default_acl_rows r
  UNION ALL SELECT 'safe_role_settings',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY database, role, setting), '[]'::jsonb) FROM safe_setting_rows r
)
SELECT jsonb_build_object(
  'unit', 'R01_BOOTSTRAP_METADATA_ONLY', 'format_version', 3,
  'captured_at', statement_timestamp(), 'database_name', current_database(),
  'session_role', session_user, 'server_version', current_setting('server_version'),
  'server_version_num', current_setting('server_version_num')::integer,
  'transaction_read_only', current_setting('transaction_read_only'),
  'normalization', jsonb_build_object('search_path', current_setting('search_path'),
    'section_hash', 'md5(ordered JSONB array::text); no OIDs or observation times',
    'rev10_comparison', 'body_md5 is directly comparable; full DDL/expression hashes use a new pinned-path format'),
  'limitations', jsonb_build_array(
    'Metadata capture only; full schema parity and Auth/PostgREST behavior are NOT verified.',
    'No application/Auth data, sequence state, migration-ledger rows, provider settings or hosted service versions are read.',
    'Managed relation metadata describes a contract, not permission to replace managed schemas.',
    'Role/managed-platform differences require explicit review; a section mismatch is not permission to copy hosted operational roles.',
    'Text-function dependency completeness, reference fixtures and closure readiness remain separate checks.'
  ),
  'required_objects', jsonb_build_object(
    'needs', to_regclass('public.needs') IS NOT NULL,
    'auth_users', to_regclass('auth.users') IS NOT NULL,
    'auth_identities', to_regclass('auth.identities') IS NOT NULL,
    'authenticator', EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticator'),
    'closure_pre_request', to_regprocedure('public.rpc_closure_api_guard()') IS NOT NULL),
  'normalized_sections', (SELECT jsonb_object_agg(name, jsonb_build_object(
    'row_count', jsonb_array_length(items), 'md5', md5(items::text)) ORDER BY name) FROM catalog_sections),
  -- Full metadata rows make a differing digest diagnosable and allow a faithful
  -- disposable bootstrap. Keep the output in the private evidence store; source
  -- definitions/defaults may include operational literals and require review
  -- before any derived schema is published. No business rows are selected.
  'catalog_sections', (SELECT jsonb_object_agg(name, items ORDER BY name) FROM catalog_sections),
  'function_definitions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', n.nspname, 'name', p.proname,
    'identity_arguments', pg_get_function_identity_arguments(p.oid),
    'definition', pg_get_functiondef(p.oid)
  ) ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid)), '[]'::jsonb)
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE (n.nspname IN ('public', 'private', 'rls_private')
      OR (n.nspname = 'auth' AND p.proname IN ('uid', 'jwt', 'role', 'email')))
      AND p.prokind IN ('f', 'p')),
  'function_inventory', (SELECT items FROM catalog_sections WHERE name = 'function_inventory'),
  'view_definitions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', c.nspname, 'name', c.relname,
    'definition', pg_get_viewdef(c.oid, true)
  ) ORDER BY c.nspname, c.relname), '[]'::jsonb)
    FROM app_relations c WHERE c.relkind = 'v'),
  'schemas', (SELECT items FROM catalog_sections WHERE name = 'schemas'),
  'memberships', (SELECT items FROM catalog_sections WHERE name = 'memberships'),
  'default_acl', (SELECT items FROM catalog_sections WHERE name = 'default_acl'),
  'safe_role_settings', (SELECT items FROM catalog_sections WHERE name = 'safe_role_settings'),
  'roles', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', rolname, 'superuser', rolsuper, 'inherit', rolinherit,
    'bypassrls', rolbypassrls, 'canlogin', rolcanlogin,
    'createrole', rolcreaterole, 'createdb', rolcreatedb,
    'replication', rolreplication) ORDER BY rolname), '[]'::jsonb) FROM pg_roles),
  'extensions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', e.extname, 'schema', n.nspname, 'version', e.extversion,
    'owner', pg_get_userbyid(e.extowner), 'relocatable', e.extrelocatable
  ) ORDER BY e.extname), '[]'::jsonb)
    FROM pg_extension e JOIN pg_namespace n ON n.oid = e.extnamespace),
  'sequences', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', c.nspname, 'name', c.relname, 'type', format_type(s.seqtypid, NULL),
    -- Decimal strings preserve all bigint bits through JSON/JavaScript transport.
    'start', s.seqstart::text, 'increment', s.seqincrement::text, 'min', s.seqmin::text,
    'max', s.seqmax::text, 'cache', s.seqcache::text, 'cycle', s.seqcycle,
    'owned_by', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'relation', t.relname, 'column', a.attname,
      'dependency_kind', d.deptype) ORDER BY n.nspname, t.relname, a.attname), '[]'::jsonb)
      FROM pg_depend d JOIN pg_class t ON t.oid = d.refobjid
        JOIN pg_namespace n ON n.oid = t.relnamespace
        JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = d.refobjsubid
      WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid
        AND d.refclassid = 'pg_class'::regclass AND d.deptype IN ('a', 'i'))
  ) ORDER BY c.nspname, c.relname), '[]'::jsonb)
    FROM pg_sequence s JOIN app_relations c ON c.oid = s.seqrelid),
  'event_triggers', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', evtname, 'event', evtevent, 'owner', pg_get_userbyid(evtowner),
    'function_signature', evtfoid::regprocedure::text,
    'enabled', evtenabled, 'tags', evttags) ORDER BY evtname), '[]'::jsonb) FROM pg_event_trigger),
  'needs_relation', (SELECT to_jsonb(r) FROM relation_rows r WHERE schema = 'public' AND name = 'needs'),
  'needs_policies', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb)
    FROM policy_rows r WHERE schema = 'public' AND relation = 'needs'),
  'needs_column_select', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'role', r.rolname, 'column', a.attname,
    'table_select', has_table_privilege(r.oid, c.oid, 'SELECT'),
    'effective_select', has_column_privilege(r.oid, c.oid, a.attnum, 'SELECT')
  ) ORDER BY r.rolname, a.attnum), '[]'::jsonb)
    FROM app_relations c JOIN pg_attribute a ON a.attrelid = c.oid
      CROSS JOIN pg_roles r
    WHERE c.nspname = 'public' AND c.relname = 'needs'
      AND a.attnum > 0 AND NOT a.attisdropped
      AND r.rolname IN ('anon', 'authenticated', 'authenticator', 'service_role')),
  'managed_auth_relations', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb)
    FROM relation_rows r WHERE schema = 'auth'),
  'managed_auth_constraints', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY relation, name), '[]'::jsonb)
    FROM constraint_rows r WHERE schema = 'auth'),
  'managed_auth_triggers', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY relation, name), '[]'::jsonb)
    FROM trigger_rows r WHERE schema = 'auth'),
  'unsupported_shapes', jsonb_build_object(
    'nonordinary_application_relations', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', nspname, 'name', relname, 'kind', relkind,
      'persistence', relpersistence, 'is_partition', relispartition)
      ORDER BY nspname, relname), '[]'::jsonb) FROM app_relations
      WHERE relkind NOT IN ('r', 'S', 'v') OR relpersistence <> 'p' OR relispartition),
    'inheritance', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'child', i.inhrelid::regclass::text, 'parent', i.inhparent::regclass::text,
      'sequence', i.inhseqno) ORDER BY i.inhrelid::regclass::text, i.inhseqno), '[]'::jsonb)
      FROM pg_inherits i WHERE i.inhrelid IN (SELECT oid FROM app_relations)
        OR i.inhparent IN (SELECT oid FROM app_relations)),
    'rewrite_rules', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'relation', r.ev_class::regclass::text, 'name', r.rulename,
      'definition_md5', md5(pg_get_ruledef(r.oid, true)))
      ORDER BY r.ev_class::regclass::text, r.rulename), '[]'::jsonb)
      FROM pg_rewrite r WHERE r.ev_class IN (SELECT oid FROM app_relations)
        AND NOT (r.rulename = '_RETURN' AND EXISTS (
          SELECT 1 FROM app_relations c WHERE c.oid = r.ev_class AND c.relkind = 'v'))),
    'custom_types', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', t.typname, 'kind', t.typtype)
      ORDER BY n.nspname, t.typname), '[]'::jsonb)
      FROM pg_type t JOIN app_namespaces n ON n.oid = t.typnamespace
      WHERE t.typtype IN ('e', 'd', 'r', 'm') OR (t.typtype = 'b' AND t.typelem = 0)
        OR (t.typtype = 'c'
        AND EXISTS (SELECT 1 FROM pg_class c WHERE c.oid = t.typrelid AND c.relkind = 'c'))),
    'collations', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', c.collname)
      ORDER BY n.nspname, c.collname), '[]'::jsonb)
      FROM pg_collation c JOIN app_namespaces n ON n.oid = c.collnamespace),
    'operators', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', o.oprname,
      'left_type', CASE WHEN o.oprleft = 0 THEN NULL ELSE format_type(o.oprleft, NULL) END,
      'right_type', CASE WHEN o.oprright = 0 THEN NULL ELSE format_type(o.oprright, NULL) END)
      ORDER BY n.nspname, o.oprname, o.oprleft::regtype::text, o.oprright::regtype::text), '[]'::jsonb)
      FROM pg_operator o JOIN app_namespaces n ON n.oid = o.oprnamespace),
    'casts', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'source', format_type(c.castsource, NULL), 'target', format_type(c.casttarget, NULL),
      'context', c.castcontext, 'method', c.castmethod)
      ORDER BY format_type(c.castsource, NULL), format_type(c.casttarget, NULL)), '[]'::jsonb)
      FROM pg_cast c JOIN pg_type s ON s.oid = c.castsource JOIN pg_type t ON t.oid = c.casttarget
      WHERE s.typnamespace IN (SELECT oid FROM app_namespaces)
        OR t.typnamespace IN (SELECT oid FROM app_namespaces)),
    'aggregate_or_window_functions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', p.proname, 'kind', p.prokind,
      'arguments', pg_get_function_identity_arguments(p.oid))
      ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid)), '[]'::jsonb)
      FROM pg_proc p JOIN app_namespaces n ON n.oid = p.pronamespace
      WHERE p.prokind NOT IN ('f', 'p'))
  )
) INTO actual;
SELECT jsonb_object_agg(key,jsonb_build_object('row_count',jsonb_array_length(value),'sha256',encode(sha256(convert_to(value::text,'UTF8')),'hex'))) INTO observed FROM jsonb_each(actual->'catalog_sections');
expected:='{"application_relations":{"row_count":170,"sha256":"9f859438ed32b7d80d5bbf9bb443d4a522d7d2424642739a5b59307cd9727ba0"},"constraints":{"row_count":1188,"sha256":"f2b906cc870d825b3a052c5833ebf180d02a7392cf9f5a5c35b9429e577939fb"},"default_acl":{"row_count":27,"sha256":"99d917a1a8dbc30f8ec80abd241d1ae069528e6fd1a018c40648e45c38762ac2"},"function_inventory":{"row_count":854,"sha256":"44586a85cb9fe1f660de435f55d1d0a2556b16a6712b34ceb051f5a490bdd002"},"indexes":{"row_count":437,"sha256":"b0ee6cff819e5d61fe4cc0ceb772944c508b4987d724a7df6a2b86b742f06577"},"managed_relation_contract":{"row_count":6,"sha256":"0db79d616bfcaeea256d0f21db75e102c6a8341082feab0a2256dadad38634a1"},"memberships":{"row_count":24,"sha256":"402cb405ac97706ddf9990f5589b0f9b7c664e093b05032a45462f519a7c9321"},"policies":{"row_count":88,"sha256":"37acd7699ea3ab74a68b05e258a9cd69ab42d55f5a3d016bc3cfc37d1a6459f5"},"safe_role_settings":{"row_count":13,"sha256":"4392b0f53c75e6ee94fff2fa225ad1a2efb40b002d54f71cc76ca1632a77674e"},"schemas":{"row_count":8,"sha256":"2a58e6949effb453673c59514e121987bc67d66101dab47876c7bc672f178ce9"},"triggers":{"row_count":196,"sha256":"53dea20eeab83ab0cfc34f74d246631b182cde63e59e013730de5090ff7759b1"}}'::jsonb;
IF observed IS DISTINCT FROM expected THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_FULL_CATALOG_DRIFT' USING DETAIL='ACTUAL_HOSTED850_TRIGGER_O_UNATTESTED';END IF;
FOR entry IN SELECT * FROM jsonb_each_text('{"event_triggers":"ed22376d551ccd4a1c76740b83d57b476dfca81643f95dfdace6044cd7530c74","function_definitions":"690a244d6b932cfb085b3a49b8d94b5411c42d76f862c578316c6cbe1707cbea","sequences":"06f86dc6d418a8471afa428b772b61fc49e04a22df20454a608b6a053e66fe70","view_definitions":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"}'::jsonb) LOOP
 IF encode(sha256(convert_to((actual->entry.key)::text,'UTF8')),'hex') IS DISTINCT FROM entry.value THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXTRA_METADATA_DRIFT' USING DETAIL=entry.key;END IF;
END LOOP;END $catalog$;
DO $admission$ DECLARE s jsonb;BEGIN
SELECT jsonb_build_object(
 'observedAt',statement_timestamp(),
 'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker),
 'engineSetting',current_setting('composite_type_mismatch',true),
 'sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'projectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),
 'structuralReady',(select
 (select count(*)=7 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'pin_event_revision:text:false::','proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_pending'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','changed_at:timestamp with time zone:true::','conversation_id:uuid:true::','location_revision:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_results'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','assistant_message:text:true::','context_hash:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','description:text:false::','description_depends:boolean:true::','location_revision:text:true::','title:text:false::','title_depends:boolean:true::']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:7ac64bd041337bed63050ab1d685caf1',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:da806150d17097506a9545731f95c4f3',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:5d8d1a2fb5bc8d5d7cdb93ce686ed49b',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:a12fe88a4e6e77821eaf87454dd24ab6',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and true),
 'bindings',jsonb_build_array(private.data_export_policy_binding() IS NOT NULL,private.retention_execution_binding() IS NOT NULL,private.retention_need_binding() IS NOT NULL,private.retention_legal_consent_binding() IS NOT NULL,private.retention_agreement_binding() IS NOT NULL,private.retention_upload_binding() IS NOT NULL,private.retention_core_binding() IS NOT NULL,private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NOT NULL,private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NOT NULL,private.retention_operational_binding('SECURITY_LOGS_90D') IS NOT NULL,private.closure_binding_v5() IS NOT NULL,private.closure_erasure_binding_v5() IS NOT NULL),
 'sourceRows',(SELECT count(*) FROM private.closure_source_v5),
 'erasureRows',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'protected',jsonb_build_object('policies',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.retention_policy_sets x)::text,'UTF8')),'hex'),
'rules',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY policy_id,data_class),'[]'::jsonb) FROM private.retention_policy_rules x)::text,'UTF8')),'hex'),
'classes',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.retention_data_classes x)::text,'UTF8')),'hex'),
'legalDocuments',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions x)::text,'UTF8')),'hex'),
'processorMaps',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets x)::text,'UTF8')),'hex'),
'providerInventory',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory x)::text,'UTF8')),'hex'),
'legalAcceptanceCount',(SELECT count(*) FROM public.account_legal_acceptance_events)),
 'emptyWork',jsonb_build_object(
  'exportRequests',(SELECT count(*) FROM public.data_export_requests),
  'exportArtifacts',(SELECT count(*) FROM private.data_export_artifacts),
  'retentionJobs',(SELECT count(*) FROM private.retention_jobs),
  'retentionStorageActions',(SELECT count(*) FROM private.retention_storage_actions),
  'closureExecutions',(SELECT count(*) FROM private.closure_executions_v5),
  'storageObjects',(SELECT count(*) FROM storage.objects)),
 'workerJob',(SELECT jsonb_build_object('jobId',jobid,'jobName',jobname,'schedule',schedule,
  'command',command,'active',active,'database',database,'username',username)
  FROM cron.job WHERE jobname='uskoci_edge_workers'),
 'pushTrigger',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
  AND tgname='trg_wake_push_on_delivery' AND NOT tgisinternal),
 'vaultNames',jsonb_build_object('workerKey',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key'),
  'baseUrl',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')),
 'pushReadiness',(SELECT jsonb_build_object('senderVersion',sender_version,'observation',observation,
  'observedAt',observed_at,'lastSuccessAt',last_success_at,
  'freshEnabled',sender_version='PRE_V3_PUSH_READINESS_V1'
    AND (observation='PROBE_ENABLED' OR (observation='TICK_OK' AND last_success_at=observed_at))
    AND observed_at>statement_timestamp()-interval '300 seconds' AND observed_at<=statement_timestamp())
   FROM private.push_runtime_readiness WHERE singleton),
 'probeProofs',(WITH requested(worker,request_id,expected) AS (VALUES ('CLOSURE',15::bigint,'{"blocked":0,"checked":0,"closed":0,"kind":"MAINTENANCE_CHECKED","pending":0,"retention":{"blocked":0,"checked":0,"notReady":true,"pending":0,"verified":0},"verified":0}'::jsonb),
('EXPORT',14::bigint,'{"kind":"TICK_COMPLETED"}'::jsonb),
('PUSH',13::bigint,'{"enabled":true,"kind":"READINESS_RECORDED"}'::jsonb)), responses AS (
 SELECT q.*,r.id,r.status_code,r.timed_out,r.created,r.error_msg IS NOT NULL AS transport_error,
  CASE WHEN r.content IS NOT NULL AND pg_input_is_valid(r.content,'jsonb')
   THEN r.content::jsonb ELSE '{}'::jsonb END AS document,
  CASE WHEN r.content IS NOT NULL THEN encode(sha256(convert_to(r.content,'UTF8')),'hex') END AS body_sha256
 FROM requested q LEFT JOIN net._http_response r ON r.id=q.request_id
)
SELECT jsonb_agg(jsonb_build_object('worker',worker,'requestId',request_id,
 'responseCreatedAt',created,'statusCode',status_code,'timedOut',timed_out,
 'transportError',transport_error,'bodySha256',body_sha256,
 'fresh',created>statement_timestamp()-interval '300 seconds' AND created<=statement_timestamp(),
 'authenticatedExpectedResult',id IS NOT NULL AND status_code=200 AND timed_out IS false
   AND NOT transport_error AND document=expected) ORDER BY worker) FROM responses)) INTO s;
IF s->>'projectRef' IS DISTINCT FROM 'fvyqqudqvizjrxaflhex' OR s->'sourceReady' IS DISTINCT FROM 'false'::jsonb OR s->'structuralReady' IS DISTINCT FROM 'true'::jsonb OR s->'bindings' IS DISTINCT FROM '[true,true,true,true,true,true,true,true,true,true,false,false]'::jsonb OR s->'sourceRows' IS DISTINCT FROM '0'::jsonb OR s->'erasureRows' IS DISTINCT FROM '0'::jsonb OR s->>'pushTrigger' IS DISTINCT FROM 'O' OR s->'vaultNames' IS DISTINCT FROM '{"workerKey":1,"baseUrl":1}'::jsonb OR s->'workerJob' IS NULL OR s->'workerJob'->'active' IS DISTINCT FROM 'true'::jsonb OR s->'workerJob'->>'command'<>'select private.edge_worker_tick_v5()' OR s->'workerJob'->>'schedule'<>'* * * * *' OR s->'workerJob'->>'database'<>'postgres' OR s->'workerJob'->>'username'<>'postgres' OR s->'pushReadiness'->'freshEnabled' IS DISTINCT FROM 'true'::jsonb OR jsonb_array_length(s->'probeProofs')<>3 OR EXISTS(SELECT 1 FROM jsonb_array_elements(s->'probeProofs') p WHERE p->'authenticatedExpectedResult' IS DISTINCT FROM 'true'::jsonb OR p->'fresh' IS DISTINCT FROM 'true'::jsonb) OR EXISTS(SELECT 1 FROM jsonb_each(s->'emptyWork') x WHERE x.value<>'0'::jsonb) THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_RUNTIME_NOT_ADMITTED';END IF;
IF (SELECT jsonb_object_agg(k,s->k) FROM unnest(ARRAY['engineSetting','sourceDigest','schemaDigest','erasureDigest','projectionDigest','protected','workerJob','vaultNames','probeProofs']) k) IS DISTINCT FROM '{"engineSetting":null,"erasureDigest":"5138e7eff0a29a4700764062863a68dd96ca35da1eb551d21c1691b234fb79a0","probeProofs":[{"authenticatedExpectedResult":true,"bodySha256":"4ecd0b72a18244d78e3f3996073b6fd9967c3a926f8d2326e0d57af1fbb7d3ef","fresh":true,"requestId":15,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"CLOSURE"},{"authenticatedExpectedResult":true,"bodySha256":"594f259e258cb34bfb65edfca01fd727a6841a2bcc0af86fe560e5ac27c25551","fresh":true,"requestId":14,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"EXPORT"},{"authenticatedExpectedResult":true,"bodySha256":"7a9f509bbdd8f9f2ff0b971feba9819766a90f01723a2daa7f295b70b5faf53f","fresh":true,"requestId":13,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"PUSH"}],"projectionDigest":"43149b7cd6decd51e7b748bd9ddb4f7d42facf006655e076785d9f8004f1bd01","protected":{"classes":"5738e5b0edc1021fcb0075731f5a485091d83aba8276796e1fc00e5c28651a27","legalAcceptanceCount":0,"legalDocuments":"502b085337942cca998e7de191547cf11e5fe6c4039f01392b0615939a36dc1b","policies":"ea04a36cfce8cd77db28b4af813959b07d1e09def0aa7fa160daf8db80582e39","processorMaps":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","providerInventory":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","rules":"07f61b7d70ee04e17890fdf0118bdaf7f6c2e5b5facd8eed361b4225da7592fd"},"schemaDigest":"da045a1c29a888ab255e1782f67d6ef49bbb1e6880664c530ca41c9a0e080b99","sourceDigest":"dde70541e44f130cbc964a4db9531739c838ad6494b2b22d1aff2614ba804ddc","vaultNames":{"baseUrl":1,"workerKey":1},"workerJob":{"active":true,"command":"select private.edge_worker_tick_v5()","database":"postgres","jobId":4,"jobName":"uskoci_edge_workers","schedule":"* * * * *","username":"postgres"}}'::jsonb THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_CAPTURE_STATE_DRIFT';END IF;
END $admission$;
DO $audit$ BEGIN IF EXISTS(SELECT 1 FROM private.marketplace_audit_log WHERE entity_id='aead87c3-0d8b-50c4-9463-bdcefcaca314'::uuid AND event_type='R10_OPERATIONAL850_SOURCE_ADMITTED' AND entity_type='SYSTEM' AND actor_user_id IS NULL AND entity_version IS NULL AND detail='{"adapterVersion":"OWNER_AF_D22_EVENT_ERASURE_V1","admissionObservedAt":"2026-12-14T13:07:14.06167+00:00","approvalContinuitySha256":"71e005692d8154fcef1a326d197a0e3b055f8a93c778237a67fa5fe935ab4354","captureSha256":"c882cfa18d21b56bd7211bd04803fe4562083791fef25294a3c01fe86241462f","erasureDigest":"5138e7eff0a29a4700764062863a68dd96ca35da1eb551d21c1691b234fb79a0","legacyClosureActivated":false,"legalPolicyAttested":false,"nativeConfigurationManifestSha256":"fbbccd9e62cdd71e16cecf16295d3d633c0081d6f844daa4c10934b3ecf5e41e","nativeQualificationSha256":"4e772dac61dbd040421992d36104cb8aeb994e3a64d6b9bf8def279f1f87c5c7","nativeRunId":49265610276,"nativeSourceSha":"28de5f7e014b040c8394ec2122f59aa588273bd2","ownerAuthority":["EXISTING_ISOLATED_LAB_CONTINUATION","OWNER_AF_D22","O-09","O-10"],"ownerR53ArchiveSha256":"e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c","protectedStateAtAdmission":{"classes":"5738e5b0edc1021fcb0075731f5a485091d83aba8276796e1fc00e5c28651a27","legalAcceptanceCount":0,"legalDocuments":"502b085337942cca998e7de191547cf11e5fe6c4039f01392b0615939a36dc1b","policies":"ea04a36cfce8cd77db28b4af813959b07d1e09def0aa7fa160daf8db80582e39","processorMaps":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","providerInventory":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","rules":"07f61b7d70ee04e17890fdf0118bdaf7f6c2e5b5facd8eed361b4225da7592fd"},"qualifiedPreimageLiteral":"b58700102e1b52a95ab29ff912073d34d31f6cf16b37807f4f277ca8d9cbb31c","readinessChange":"EXACT_SINGLE_DIGEST_LITERAL","schemaDigest":"da045a1c29a888ab255e1782f67d6ef49bbb1e6880664c530ca41c9a0e080b99","sourceDigest":"dde70541e44f130cbc964a4db9531739c838ad6494b2b22d1aff2614ba804ddc","workerProbeEvidence":[{"authenticatedExpectedResult":true,"bodySha256":"4ecd0b72a18244d78e3f3996073b6fd9967c3a926f8d2326e0d57af1fbb7d3ef","fresh":true,"requestId":15,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"CLOSURE"},{"authenticatedExpectedResult":true,"bodySha256":"594f259e258cb34bfb65edfca01fd727a6841a2bcc0af86fe560e5ac27c25551","fresh":true,"requestId":14,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"EXPORT"},{"authenticatedExpectedResult":true,"bodySha256":"7a9f509bbdd8f9f2ff0b971feba9819766a90f01723a2daa7f295b70b5faf53f","fresh":true,"requestId":13,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"PUSH"}]}'::jsonb) THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_ALREADY_RECORDED';END IF;END $audit$;
CREATE OR REPLACE FUNCTION private.retention_ai_source_ready()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select
 (select count(*)=7 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'pin_event_revision:text:false::','proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_pending'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','changed_at:timestamp with time zone:true::','conversation_id:uuid:true::','location_revision:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_results'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','assistant_message:text:true::','context_hash:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','description:text:false::','description_depends:boolean:true::','location_revision:text:true::','title:text:false::','title_depends:boolean:true::']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:7ac64bd041337bed63050ab1d685caf1',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:da806150d17097506a9545731f95c4f3',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:5d8d1a2fb5bc8d5d7cdb93ce686ed49b',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:a12fe88a4e6e77821eaf87454dd24ab6',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and private.closure_source_digest_v5()='dde70541e44f130cbc964a4db9531739c838ad6494b2b22d1aff2614ba804ddc';
$function$;
INSERT INTO private.closure_erasure_source_v5(singleton,sha256) VALUES(true,'dde70541e44f130cbc964a4db9531739c838ad6494b2b22d1aff2614ba804ddc');
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name='r10_operational_retention_20261214')<>1
 OR current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_WRONG_TARGET_OR_SOURCE';END IF;
END $target$;
DO $engine$ BEGIN
 IF current_setting('server_version_num')::integer<>170011
 OR current_setting('composite_type_mismatch',true) IS DISTINCT FROM NULL
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_ENGINE_CHANGED';END IF;
END $engine$;
DO $catalog$ DECLARE actual jsonb;observed jsonb;expected jsonb;entry record;BEGIN
WITH app_namespaces AS MATERIALIZED (
  SELECT oid, nspname FROM pg_namespace
  WHERE nspname IN ('public', 'private', 'rls_private')
), app_relations AS MATERIALIZED (
  SELECT c.*, n.nspname
  FROM pg_class c JOIN app_namespaces n ON n.oid = c.relnamespace
  WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S', 'c')
), managed_relations AS MATERIALIZED (
  SELECT c.*, n.nspname
  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE (n.nspname = 'auth' AND c.relname IN
    ('users', 'identities', 'sessions', 'refresh_tokens'))
    OR (n.nspname = 'storage' AND c.relname = 'objects')
    OR (n.nspname = 'realtime' AND c.relname = 'messages')
), target_relations AS MATERIALIZED (
  SELECT * FROM app_relations UNION ALL SELECT * FROM managed_relations
), relation_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS name, c.relkind AS kind,
    pg_get_userbyid(c.relowner) AS owner, c.relacl::text AS acl,
    c.relrowsecurity AS rls, c.relforcerowsecurity AS force_rls,
    c.relpersistence AS persistence, c.relispartition AS is_partition,
    c.relreplident AS replica_identity, c.reloptions AS options,
    am.amname AS access_method,
    (SELECT spcname FROM pg_tablespace WHERE oid = c.reltablespace) AS tablespace,
    (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'position', a.attnum, 'name', a.attname,
      'type', format_type(a.atttypid, a.atttypmod),
      'not_null', a.attnotnull, 'identity', a.attidentity,
      'generated', a.attgenerated, 'acl', a.attacl::text,
      'collation', CASE WHEN a.attcollation = 0 THEN NULL
        ELSE a.attcollation::regcollation::text END,
      'storage', a.attstorage, 'compression', a.attcompression,
      'default_or_generated', pg_get_expr(d.adbin, d.adrelid, true)
    ) ORDER BY a.attnum), '[]'::jsonb)
      FROM pg_attribute a LEFT JOIN pg_attrdef d
        ON d.adrelid = a.attrelid AND d.adnum = a.attnum
      WHERE a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped) AS columns,
    (SELECT coalesce(jsonb_agg(a.attnum ORDER BY a.attnum), '[]'::jsonb)
      FROM pg_attribute a WHERE a.attrelid = c.oid
        AND a.attnum > 0 AND a.attisdropped) AS dropped_column_positions
  FROM target_relations c LEFT JOIN pg_am am ON am.oid = c.relam
), function_rows AS MATERIALIZED (
  SELECT n.nspname AS schema, p.proname AS name,
    pg_get_function_identity_arguments(p.oid) AS identity_arguments,
    pg_get_function_result(p.oid) AS returns, p.prokind AS kind,
    l.lanname AS language, pg_get_userbyid(p.proowner) AS owner,
    p.prosecdef AS security_definer, p.provolatile AS volatility,
    p.proisstrict AS strict, p.proparallel AS parallel,
    p.proleakproof AS leakproof, p.proretset AS returns_set,
    p.procost AS cost, p.prorows AS rows, p.proconfig AS settings,
    p.proacl::text AS acl, p.pronargdefaults AS default_argument_count,
    md5(pg_get_function_arguments(p.oid)) AS pinned_arguments_md5,
    md5(p.prosrc) AS body_md5, length(p.prosrc) AS body_chars,
    md5(pg_get_functiondef(p.oid)) AS pinned_definition_md5,
    CASE WHEN p.prosupport = 0 THEN NULL
      ELSE p.prosupport::regprocedure::text END AS support_function,
    (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'role', r.rolname, 'execute', has_function_privilege(r.oid, p.oid, 'EXECUTE'),
      'schema_usage', has_schema_privilege(r.oid, n.oid, 'USAGE')
    ) ORDER BY r.rolname), '[]'::jsonb)
      FROM pg_roles r WHERE r.rolname IN
        ('anon', 'authenticated', 'authenticator', 'service_role')) AS effective_access
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    JOIN pg_language l ON l.oid = p.prolang
  WHERE (n.nspname IN ('public', 'private', 'rls_private')
    OR (n.nspname = 'auth' AND p.proname IN ('uid', 'jwt', 'role', 'email')))
    AND p.prokind IN ('f', 'p')
), constraint_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, co.conname AS name,
    co.contype AS kind, co.condeferrable AS deferrable,
    co.condeferred AS initially_deferred, co.convalidated AS validated,
    co.connoinherit AS no_inherit,
    pg_get_constraintdef(co.oid, true) AS definition
  FROM pg_constraint co JOIN target_relations c ON c.oid = co.conrelid
), index_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, x.relname AS name,
    pg_get_indexdef(i.indexrelid) AS definition, x.reloptions AS options,
    i.indisunique AS is_unique, i.indisprimary AS is_primary,
    i.indisexclusion AS is_exclusion, i.indnullsnotdistinct AS nulls_not_distinct,
    i.indisvalid AS valid, i.indisready AS ready, i.indislive AS live,
    i.indimmediate AS immediate, i.indisreplident AS replica_identity,
    (SELECT coalesce(jsonb_agg(co.conname ORDER BY co.conname), '[]'::jsonb)
      FROM pg_constraint co WHERE co.conindid = i.indexrelid
        AND co.conrelid = c.oid AND co.contype IN ('p', 'u', 'x')) AS constraints
  FROM pg_index i JOIN target_relations c ON c.oid = i.indrelid
    JOIN pg_class x ON x.oid = i.indexrelid
), policy_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, p.polname AS name,
    p.polcmd AS command, p.polpermissive AS permissive,
    (SELECT jsonb_agg(CASE WHEN r = 0 THEN 'PUBLIC'
      ELSE pg_get_userbyid(r) END ORDER BY CASE WHEN r = 0 THEN 'PUBLIC'
      ELSE pg_get_userbyid(r) END) FROM unnest(p.polroles) r) AS roles,
    pg_get_expr(p.polqual, p.polrelid, true) AS using_expression,
    pg_get_expr(p.polwithcheck, p.polrelid, true) AS with_check_expression
  FROM pg_policy p JOIN target_relations c ON c.oid = p.polrelid
), trigger_rows AS MATERIALIZED (
  SELECT n.nspname AS schema, c.relname AS relation, t.tgname AS name,
    pg_get_triggerdef(t.oid, true) AS definition, t.tgenabled AS enabled,
    t.tgfoid::regprocedure::text AS function_signature,
    t.tgdeferrable AS deferrable, t.tginitdeferred AS initially_deferred
  FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    JOIN pg_proc f ON f.oid = t.tgfoid
    JOIN pg_namespace fn ON fn.oid = f.pronamespace
  WHERE NOT t.tgisinternal AND (c.oid IN (SELECT oid FROM target_relations)
    OR fn.nspname IN ('public', 'private', 'rls_private'))
), schema_rows AS MATERIALIZED (
  SELECT nspname AS name, pg_get_userbyid(nspowner) AS owner, nspacl::text AS acl
  FROM pg_namespace WHERE nspname IN ('public', 'private', 'rls_private',
    'auth', 'storage', 'realtime', 'extensions', 'graphql_public')
), membership_rows AS MATERIALIZED (
  SELECT pg_get_userbyid(m.roleid) AS role, pg_get_userbyid(m.member) AS member,
    pg_get_userbyid(m.grantor) AS grantor, m.admin_option,
    m.inherit_option, m.set_option
  FROM pg_auth_members m
), default_acl_rows AS MATERIALIZED (
  SELECT pg_get_userbyid(d.defaclrole) AS owner,
    CASE WHEN d.defaclnamespace = 0 THEN NULL
      ELSE d.defaclnamespace::regnamespace::text END AS schema,
    d.defaclobjtype AS kind, d.defaclacl::text AS acl
  FROM pg_default_acl d
), safe_setting_rows AS MATERIALIZED (
  SELECT CASE WHEN s.setdatabase = 0 THEN NULL
      ELSE (SELECT datname FROM pg_database WHERE oid = s.setdatabase) END AS database,
    CASE WHEN s.setrole = 0 THEN NULL ELSE pg_get_userbyid(s.setrole) END AS role,
    x.setting
  FROM pg_db_role_setting s CROSS JOIN LATERAL unnest(s.setconfig) x(setting)
  WHERE split_part(x.setting, '=', 1) IN ('search_path', 'pgrst.db_schemas',
    'pgrst.db_extra_search_path', 'pgrst.db_pre_request', 'pgrst.db_root_spec',
    'statement_timeout', 'idle_in_transaction_session_timeout', 'lock_timeout',
    'default_transaction_read_only')
), catalog_sections AS (
  SELECT 'application_relations' AS name,
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name), '[]'::jsonb) AS items
    FROM relation_rows r WHERE schema IN ('public', 'private', 'rls_private')
  UNION ALL SELECT 'managed_relation_contract',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name), '[]'::jsonb)
    FROM relation_rows r WHERE schema IN ('auth', 'storage', 'realtime')
  UNION ALL SELECT 'constraints',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM constraint_rows r
  UNION ALL SELECT 'indexes',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM index_rows r
  UNION ALL SELECT 'policies',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM policy_rows r
  UNION ALL SELECT 'triggers',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM trigger_rows r
  UNION ALL SELECT 'function_inventory',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name, identity_arguments), '[]'::jsonb) FROM function_rows r
  UNION ALL SELECT 'schemas',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb) FROM schema_rows r
  UNION ALL SELECT 'memberships',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY role, member, grantor), '[]'::jsonb) FROM membership_rows r
  UNION ALL SELECT 'default_acl',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY owner, schema, kind), '[]'::jsonb) FROM default_acl_rows r
  UNION ALL SELECT 'safe_role_settings',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY database, role, setting), '[]'::jsonb) FROM safe_setting_rows r
)
SELECT jsonb_build_object(
  'unit', 'R01_BOOTSTRAP_METADATA_ONLY', 'format_version', 3,
  'captured_at', statement_timestamp(), 'database_name', current_database(),
  'session_role', session_user, 'server_version', current_setting('server_version'),
  'server_version_num', current_setting('server_version_num')::integer,
  'transaction_read_only', current_setting('transaction_read_only'),
  'normalization', jsonb_build_object('search_path', current_setting('search_path'),
    'section_hash', 'md5(ordered JSONB array::text); no OIDs or observation times',
    'rev10_comparison', 'body_md5 is directly comparable; full DDL/expression hashes use a new pinned-path format'),
  'limitations', jsonb_build_array(
    'Metadata capture only; full schema parity and Auth/PostgREST behavior are NOT verified.',
    'No application/Auth data, sequence state, migration-ledger rows, provider settings or hosted service versions are read.',
    'Managed relation metadata describes a contract, not permission to replace managed schemas.',
    'Role/managed-platform differences require explicit review; a section mismatch is not permission to copy hosted operational roles.',
    'Text-function dependency completeness, reference fixtures and closure readiness remain separate checks.'
  ),
  'required_objects', jsonb_build_object(
    'needs', to_regclass('public.needs') IS NOT NULL,
    'auth_users', to_regclass('auth.users') IS NOT NULL,
    'auth_identities', to_regclass('auth.identities') IS NOT NULL,
    'authenticator', EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticator'),
    'closure_pre_request', to_regprocedure('public.rpc_closure_api_guard()') IS NOT NULL),
  'normalized_sections', (SELECT jsonb_object_agg(name, jsonb_build_object(
    'row_count', jsonb_array_length(items), 'md5', md5(items::text)) ORDER BY name) FROM catalog_sections),
  -- Full metadata rows make a differing digest diagnosable and allow a faithful
  -- disposable bootstrap. Keep the output in the private evidence store; source
  -- definitions/defaults may include operational literals and require review
  -- before any derived schema is published. No business rows are selected.
  'catalog_sections', (SELECT jsonb_object_agg(name, items ORDER BY name) FROM catalog_sections),
  'function_definitions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', n.nspname, 'name', p.proname,
    'identity_arguments', pg_get_function_identity_arguments(p.oid),
    'definition', pg_get_functiondef(p.oid)
  ) ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid)), '[]'::jsonb)
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE (n.nspname IN ('public', 'private', 'rls_private')
      OR (n.nspname = 'auth' AND p.proname IN ('uid', 'jwt', 'role', 'email')))
      AND p.prokind IN ('f', 'p')),
  'function_inventory', (SELECT items FROM catalog_sections WHERE name = 'function_inventory'),
  'view_definitions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', c.nspname, 'name', c.relname,
    'definition', pg_get_viewdef(c.oid, true)
  ) ORDER BY c.nspname, c.relname), '[]'::jsonb)
    FROM app_relations c WHERE c.relkind = 'v'),
  'schemas', (SELECT items FROM catalog_sections WHERE name = 'schemas'),
  'memberships', (SELECT items FROM catalog_sections WHERE name = 'memberships'),
  'default_acl', (SELECT items FROM catalog_sections WHERE name = 'default_acl'),
  'safe_role_settings', (SELECT items FROM catalog_sections WHERE name = 'safe_role_settings'),
  'roles', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', rolname, 'superuser', rolsuper, 'inherit', rolinherit,
    'bypassrls', rolbypassrls, 'canlogin', rolcanlogin,
    'createrole', rolcreaterole, 'createdb', rolcreatedb,
    'replication', rolreplication) ORDER BY rolname), '[]'::jsonb) FROM pg_roles),
  'extensions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', e.extname, 'schema', n.nspname, 'version', e.extversion,
    'owner', pg_get_userbyid(e.extowner), 'relocatable', e.extrelocatable
  ) ORDER BY e.extname), '[]'::jsonb)
    FROM pg_extension e JOIN pg_namespace n ON n.oid = e.extnamespace),
  'sequences', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', c.nspname, 'name', c.relname, 'type', format_type(s.seqtypid, NULL),
    -- Decimal strings preserve all bigint bits through JSON/JavaScript transport.
    'start', s.seqstart::text, 'increment', s.seqincrement::text, 'min', s.seqmin::text,
    'max', s.seqmax::text, 'cache', s.seqcache::text, 'cycle', s.seqcycle,
    'owned_by', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'relation', t.relname, 'column', a.attname,
      'dependency_kind', d.deptype) ORDER BY n.nspname, t.relname, a.attname), '[]'::jsonb)
      FROM pg_depend d JOIN pg_class t ON t.oid = d.refobjid
        JOIN pg_namespace n ON n.oid = t.relnamespace
        JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = d.refobjsubid
      WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid
        AND d.refclassid = 'pg_class'::regclass AND d.deptype IN ('a', 'i'))
  ) ORDER BY c.nspname, c.relname), '[]'::jsonb)
    FROM pg_sequence s JOIN app_relations c ON c.oid = s.seqrelid),
  'event_triggers', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', evtname, 'event', evtevent, 'owner', pg_get_userbyid(evtowner),
    'function_signature', evtfoid::regprocedure::text,
    'enabled', evtenabled, 'tags', evttags) ORDER BY evtname), '[]'::jsonb) FROM pg_event_trigger),
  'needs_relation', (SELECT to_jsonb(r) FROM relation_rows r WHERE schema = 'public' AND name = 'needs'),
  'needs_policies', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb)
    FROM policy_rows r WHERE schema = 'public' AND relation = 'needs'),
  'needs_column_select', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'role', r.rolname, 'column', a.attname,
    'table_select', has_table_privilege(r.oid, c.oid, 'SELECT'),
    'effective_select', has_column_privilege(r.oid, c.oid, a.attnum, 'SELECT')
  ) ORDER BY r.rolname, a.attnum), '[]'::jsonb)
    FROM app_relations c JOIN pg_attribute a ON a.attrelid = c.oid
      CROSS JOIN pg_roles r
    WHERE c.nspname = 'public' AND c.relname = 'needs'
      AND a.attnum > 0 AND NOT a.attisdropped
      AND r.rolname IN ('anon', 'authenticated', 'authenticator', 'service_role')),
  'managed_auth_relations', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb)
    FROM relation_rows r WHERE schema = 'auth'),
  'managed_auth_constraints', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY relation, name), '[]'::jsonb)
    FROM constraint_rows r WHERE schema = 'auth'),
  'managed_auth_triggers', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY relation, name), '[]'::jsonb)
    FROM trigger_rows r WHERE schema = 'auth'),
  'unsupported_shapes', jsonb_build_object(
    'nonordinary_application_relations', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', nspname, 'name', relname, 'kind', relkind,
      'persistence', relpersistence, 'is_partition', relispartition)
      ORDER BY nspname, relname), '[]'::jsonb) FROM app_relations
      WHERE relkind NOT IN ('r', 'S', 'v') OR relpersistence <> 'p' OR relispartition),
    'inheritance', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'child', i.inhrelid::regclass::text, 'parent', i.inhparent::regclass::text,
      'sequence', i.inhseqno) ORDER BY i.inhrelid::regclass::text, i.inhseqno), '[]'::jsonb)
      FROM pg_inherits i WHERE i.inhrelid IN (SELECT oid FROM app_relations)
        OR i.inhparent IN (SELECT oid FROM app_relations)),
    'rewrite_rules', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'relation', r.ev_class::regclass::text, 'name', r.rulename,
      'definition_md5', md5(pg_get_ruledef(r.oid, true)))
      ORDER BY r.ev_class::regclass::text, r.rulename), '[]'::jsonb)
      FROM pg_rewrite r WHERE r.ev_class IN (SELECT oid FROM app_relations)
        AND NOT (r.rulename = '_RETURN' AND EXISTS (
          SELECT 1 FROM app_relations c WHERE c.oid = r.ev_class AND c.relkind = 'v'))),
    'custom_types', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', t.typname, 'kind', t.typtype)
      ORDER BY n.nspname, t.typname), '[]'::jsonb)
      FROM pg_type t JOIN app_namespaces n ON n.oid = t.typnamespace
      WHERE t.typtype IN ('e', 'd', 'r', 'm') OR (t.typtype = 'b' AND t.typelem = 0)
        OR (t.typtype = 'c'
        AND EXISTS (SELECT 1 FROM pg_class c WHERE c.oid = t.typrelid AND c.relkind = 'c'))),
    'collations', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', c.collname)
      ORDER BY n.nspname, c.collname), '[]'::jsonb)
      FROM pg_collation c JOIN app_namespaces n ON n.oid = c.collnamespace),
    'operators', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', o.oprname,
      'left_type', CASE WHEN o.oprleft = 0 THEN NULL ELSE format_type(o.oprleft, NULL) END,
      'right_type', CASE WHEN o.oprright = 0 THEN NULL ELSE format_type(o.oprright, NULL) END)
      ORDER BY n.nspname, o.oprname, o.oprleft::regtype::text, o.oprright::regtype::text), '[]'::jsonb)
      FROM pg_operator o JOIN app_namespaces n ON n.oid = o.oprnamespace),
    'casts', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'source', format_type(c.castsource, NULL), 'target', format_type(c.casttarget, NULL),
      'context', c.castcontext, 'method', c.castmethod)
      ORDER BY format_type(c.castsource, NULL), format_type(c.casttarget, NULL)), '[]'::jsonb)
      FROM pg_cast c JOIN pg_type s ON s.oid = c.castsource JOIN pg_type t ON t.oid = c.casttarget
      WHERE s.typnamespace IN (SELECT oid FROM app_namespaces)
        OR t.typnamespace IN (SELECT oid FROM app_namespaces)),
    'aggregate_or_window_functions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', p.proname, 'kind', p.prokind,
      'arguments', pg_get_function_identity_arguments(p.oid))
      ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid)), '[]'::jsonb)
      FROM pg_proc p JOIN app_namespaces n ON n.oid = p.pronamespace
      WHERE p.prokind NOT IN ('f', 'p'))
  )
) INTO actual;
SELECT jsonb_object_agg(key,jsonb_build_object('row_count',jsonb_array_length(value),'sha256',encode(sha256(convert_to(value::text,'UTF8')),'hex'))) INTO observed FROM jsonb_each(actual->'catalog_sections');
expected:='{"application_relations":{"row_count":170,"sha256":"9f859438ed32b7d80d5bbf9bb443d4a522d7d2424642739a5b59307cd9727ba0"},"constraints":{"row_count":1188,"sha256":"f2b906cc870d825b3a052c5833ebf180d02a7392cf9f5a5c35b9429e577939fb"},"default_acl":{"row_count":27,"sha256":"99d917a1a8dbc30f8ec80abd241d1ae069528e6fd1a018c40648e45c38762ac2"},"function_inventory":{"row_count":854,"sha256":"de56f7351aed94564aa985dca8508feb75d30ece19dd3ce2b6c67e1e185af25d"},"indexes":{"row_count":437,"sha256":"b0ee6cff819e5d61fe4cc0ceb772944c508b4987d724a7df6a2b86b742f06577"},"managed_relation_contract":{"row_count":6,"sha256":"0db79d616bfcaeea256d0f21db75e102c6a8341082feab0a2256dadad38634a1"},"memberships":{"row_count":24,"sha256":"402cb405ac97706ddf9990f5589b0f9b7c664e093b05032a45462f519a7c9321"},"policies":{"row_count":88,"sha256":"37acd7699ea3ab74a68b05e258a9cd69ab42d55f5a3d016bc3cfc37d1a6459f5"},"safe_role_settings":{"row_count":13,"sha256":"4392b0f53c75e6ee94fff2fa225ad1a2efb40b002d54f71cc76ca1632a77674e"},"schemas":{"row_count":8,"sha256":"2a58e6949effb453673c59514e121987bc67d66101dab47876c7bc672f178ce9"},"triggers":{"row_count":196,"sha256":"53dea20eeab83ab0cfc34f74d246631b182cde63e59e013730de5090ff7759b1"}}'::jsonb;
IF observed IS DISTINCT FROM expected THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_FULL_CATALOG_DRIFT' USING DETAIL='HOSTED850_SINGLE_READINESS_LITERAL_ADMITTED';END IF;
FOR entry IN SELECT * FROM jsonb_each_text('{"event_triggers":"ed22376d551ccd4a1c76740b83d57b476dfca81643f95dfdace6044cd7530c74","function_definitions":"48c6d77520195764549f250fa62ab2bfcd0670019f529ab67b76023be5732f12","sequences":"06f86dc6d418a8471afa428b772b61fc49e04a22df20454a608b6a053e66fe70","view_definitions":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"}'::jsonb) LOOP
 IF encode(sha256(convert_to((actual->entry.key)::text,'UTF8')),'hex') IS DISTINCT FROM entry.value THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXTRA_METADATA_DRIFT' USING DETAIL=entry.key;END IF;
END LOOP;END $catalog$;
DO $admission$ DECLARE s jsonb;BEGIN
SELECT jsonb_build_object(
 'observedAt',statement_timestamp(),
 'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker),
 'engineSetting',current_setting('composite_type_mismatch',true),
 'sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'projectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),
 'structuralReady',(select
 (select count(*)=7 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'pin_event_revision:text:false::','proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_pending'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','changed_at:timestamp with time zone:true::','conversation_id:uuid:true::','location_revision:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_results'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','assistant_message:text:true::','context_hash:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','description:text:false::','description_depends:boolean:true::','location_revision:text:true::','title:text:false::','title_depends:boolean:true::']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:7ac64bd041337bed63050ab1d685caf1',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:da806150d17097506a9545731f95c4f3',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:5d8d1a2fb5bc8d5d7cdb93ce686ed49b',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:a12fe88a4e6e77821eaf87454dd24ab6',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and true),
 'bindings',jsonb_build_array(private.data_export_policy_binding() IS NOT NULL,private.retention_execution_binding() IS NOT NULL,private.retention_need_binding() IS NOT NULL,private.retention_legal_consent_binding() IS NOT NULL,private.retention_agreement_binding() IS NOT NULL,private.retention_upload_binding() IS NOT NULL,private.retention_core_binding() IS NOT NULL,private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NOT NULL,private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NOT NULL,private.retention_operational_binding('SECURITY_LOGS_90D') IS NOT NULL,private.closure_binding_v5() IS NOT NULL,private.closure_erasure_binding_v5() IS NOT NULL),
 'sourceRows',(SELECT count(*) FROM private.closure_source_v5),
 'erasureRows',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'protected',jsonb_build_object('policies',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.retention_policy_sets x)::text,'UTF8')),'hex'),
'rules',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY policy_id,data_class),'[]'::jsonb) FROM private.retention_policy_rules x)::text,'UTF8')),'hex'),
'classes',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.retention_data_classes x)::text,'UTF8')),'hex'),
'legalDocuments',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions x)::text,'UTF8')),'hex'),
'processorMaps',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets x)::text,'UTF8')),'hex'),
'providerInventory',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory x)::text,'UTF8')),'hex'),
'legalAcceptanceCount',(SELECT count(*) FROM public.account_legal_acceptance_events)),
 'emptyWork',jsonb_build_object(
  'exportRequests',(SELECT count(*) FROM public.data_export_requests),
  'exportArtifacts',(SELECT count(*) FROM private.data_export_artifacts),
  'retentionJobs',(SELECT count(*) FROM private.retention_jobs),
  'retentionStorageActions',(SELECT count(*) FROM private.retention_storage_actions),
  'closureExecutions',(SELECT count(*) FROM private.closure_executions_v5),
  'storageObjects',(SELECT count(*) FROM storage.objects)),
 'workerJob',(SELECT jsonb_build_object('jobId',jobid,'jobName',jobname,'schedule',schedule,
  'command',command,'active',active,'database',database,'username',username)
  FROM cron.job WHERE jobname='uskoci_edge_workers'),
 'pushTrigger',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
  AND tgname='trg_wake_push_on_delivery' AND NOT tgisinternal),
 'vaultNames',jsonb_build_object('workerKey',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key'),
  'baseUrl',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')),
 'pushReadiness',(SELECT jsonb_build_object('senderVersion',sender_version,'observation',observation,
  'observedAt',observed_at,'lastSuccessAt',last_success_at,
  'freshEnabled',sender_version='PRE_V3_PUSH_READINESS_V1'
    AND (observation='PROBE_ENABLED' OR (observation='TICK_OK' AND last_success_at=observed_at))
    AND observed_at>statement_timestamp()-interval '300 seconds' AND observed_at<=statement_timestamp())
   FROM private.push_runtime_readiness WHERE singleton),
 'probeProofs',(WITH requested(worker,request_id,expected) AS (VALUES ('CLOSURE',15::bigint,'{"blocked":0,"checked":0,"closed":0,"kind":"MAINTENANCE_CHECKED","pending":0,"retention":{"blocked":0,"checked":0,"notReady":true,"pending":0,"verified":0},"verified":0}'::jsonb),
('EXPORT',14::bigint,'{"kind":"TICK_COMPLETED"}'::jsonb),
('PUSH',13::bigint,'{"enabled":true,"kind":"READINESS_RECORDED"}'::jsonb)), responses AS (
 SELECT q.*,r.id,r.status_code,r.timed_out,r.created,r.error_msg IS NOT NULL AS transport_error,
  CASE WHEN r.content IS NOT NULL AND pg_input_is_valid(r.content,'jsonb')
   THEN r.content::jsonb ELSE '{}'::jsonb END AS document,
  CASE WHEN r.content IS NOT NULL THEN encode(sha256(convert_to(r.content,'UTF8')),'hex') END AS body_sha256
 FROM requested q LEFT JOIN net._http_response r ON r.id=q.request_id
)
SELECT jsonb_agg(jsonb_build_object('worker',worker,'requestId',request_id,
 'responseCreatedAt',created,'statusCode',status_code,'timedOut',timed_out,
 'transportError',transport_error,'bodySha256',body_sha256,
 'fresh',created>statement_timestamp()-interval '300 seconds' AND created<=statement_timestamp(),
 'authenticatedExpectedResult',id IS NOT NULL AND status_code=200 AND timed_out IS false
   AND NOT transport_error AND document=expected) ORDER BY worker) FROM responses)) INTO s;
IF s->>'projectRef' IS DISTINCT FROM 'fvyqqudqvizjrxaflhex' OR s->'sourceReady' IS DISTINCT FROM 'true'::jsonb OR s->'structuralReady' IS DISTINCT FROM 'true'::jsonb OR s->'bindings' IS DISTINCT FROM '[true,true,true,true,true,true,true,true,true,true,false,true]'::jsonb OR s->'sourceRows' IS DISTINCT FROM '0'::jsonb OR s->'erasureRows' IS DISTINCT FROM '1'::jsonb OR s->>'pushTrigger' IS DISTINCT FROM 'O' OR s->'vaultNames' IS DISTINCT FROM '{"workerKey":1,"baseUrl":1}'::jsonb OR s->'workerJob' IS NULL OR s->'workerJob'->'active' IS DISTINCT FROM 'true'::jsonb OR s->'workerJob'->>'command'<>'select private.edge_worker_tick_v5()' OR s->'workerJob'->>'schedule'<>'* * * * *' OR s->'workerJob'->>'database'<>'postgres' OR s->'workerJob'->>'username'<>'postgres' OR s->'pushReadiness'->'freshEnabled' IS DISTINCT FROM 'true'::jsonb OR jsonb_array_length(s->'probeProofs')<>3 OR EXISTS(SELECT 1 FROM jsonb_array_elements(s->'probeProofs') p WHERE p->'authenticatedExpectedResult' IS DISTINCT FROM 'true'::jsonb OR p->'fresh' IS DISTINCT FROM 'true'::jsonb) OR EXISTS(SELECT 1 FROM jsonb_each(s->'emptyWork') x WHERE x.value<>'0'::jsonb) THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_RUNTIME_NOT_ADMITTED';END IF;
IF (SELECT jsonb_object_agg(k,s->k) FROM unnest(ARRAY['engineSetting','sourceDigest','schemaDigest','erasureDigest','projectionDigest','protected','workerJob','vaultNames','probeProofs']) k) IS DISTINCT FROM '{"engineSetting":null,"erasureDigest":"5138e7eff0a29a4700764062863a68dd96ca35da1eb551d21c1691b234fb79a0","probeProofs":[{"authenticatedExpectedResult":true,"bodySha256":"4ecd0b72a18244d78e3f3996073b6fd9967c3a926f8d2326e0d57af1fbb7d3ef","fresh":true,"requestId":15,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"CLOSURE"},{"authenticatedExpectedResult":true,"bodySha256":"594f259e258cb34bfb65edfca01fd727a6841a2bcc0af86fe560e5ac27c25551","fresh":true,"requestId":14,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"EXPORT"},{"authenticatedExpectedResult":true,"bodySha256":"7a9f509bbdd8f9f2ff0b971feba9819766a90f01723a2daa7f295b70b5faf53f","fresh":true,"requestId":13,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"PUSH"}],"projectionDigest":"43149b7cd6decd51e7b748bd9ddb4f7d42facf006655e076785d9f8004f1bd01","protected":{"classes":"5738e5b0edc1021fcb0075731f5a485091d83aba8276796e1fc00e5c28651a27","legalAcceptanceCount":0,"legalDocuments":"502b085337942cca998e7de191547cf11e5fe6c4039f01392b0615939a36dc1b","policies":"ea04a36cfce8cd77db28b4af813959b07d1e09def0aa7fa160daf8db80582e39","processorMaps":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","providerInventory":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","rules":"07f61b7d70ee04e17890fdf0118bdaf7f6c2e5b5facd8eed361b4225da7592fd"},"schemaDigest":"da045a1c29a888ab255e1782f67d6ef49bbb1e6880664c530ca41c9a0e080b99","sourceDigest":"dde70541e44f130cbc964a4db9531739c838ad6494b2b22d1aff2614ba804ddc","vaultNames":{"baseUrl":1,"workerKey":1},"workerJob":{"active":true,"command":"select private.edge_worker_tick_v5()","database":"postgres","jobId":4,"jobName":"uskoci_edge_workers","schedule":"* * * * *","username":"postgres"}}'::jsonb THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_CAPTURE_STATE_DRIFT';END IF;
IF (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM s->>'sourceDigest' OR private.closure_erasure_binding_v5()->>'adapterVersion'<>'OWNER_AF_D22_EVENT_ERASURE_V1' OR private.closure_erasure_binding_v5()->>'provenance'<>'OWNER_AF_D22' OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_EVENT_ERASURE_DRIFT';END IF;
END $admission$;
SELECT private.audit_marketplace(NULL,'R10_OPERATIONAL850_SOURCE_ADMITTED','SYSTEM','aead87c3-0d8b-50c4-9463-bdcefcaca314'::uuid,NULL,'{"adapterVersion":"OWNER_AF_D22_EVENT_ERASURE_V1","admissionObservedAt":"2026-12-14T13:07:14.06167+00:00","approvalContinuitySha256":"71e005692d8154fcef1a326d197a0e3b055f8a93c778237a67fa5fe935ab4354","captureSha256":"c882cfa18d21b56bd7211bd04803fe4562083791fef25294a3c01fe86241462f","erasureDigest":"5138e7eff0a29a4700764062863a68dd96ca35da1eb551d21c1691b234fb79a0","legacyClosureActivated":false,"legalPolicyAttested":false,"nativeConfigurationManifestSha256":"fbbccd9e62cdd71e16cecf16295d3d633c0081d6f844daa4c10934b3ecf5e41e","nativeQualificationSha256":"4e772dac61dbd040421992d36104cb8aeb994e3a64d6b9bf8def279f1f87c5c7","nativeRunId":49265610276,"nativeSourceSha":"28de5f7e014b040c8394ec2122f59aa588273bd2","ownerAuthority":["EXISTING_ISOLATED_LAB_CONTINUATION","OWNER_AF_D22","O-09","O-10"],"ownerR53ArchiveSha256":"e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c","protectedStateAtAdmission":{"classes":"5738e5b0edc1021fcb0075731f5a485091d83aba8276796e1fc00e5c28651a27","legalAcceptanceCount":0,"legalDocuments":"502b085337942cca998e7de191547cf11e5fe6c4039f01392b0615939a36dc1b","policies":"ea04a36cfce8cd77db28b4af813959b07d1e09def0aa7fa160daf8db80582e39","processorMaps":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","providerInventory":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","rules":"07f61b7d70ee04e17890fdf0118bdaf7f6c2e5b5facd8eed361b4225da7592fd"},"qualifiedPreimageLiteral":"b58700102e1b52a95ab29ff912073d34d31f6cf16b37807f4f277ca8d9cbb31c","readinessChange":"EXACT_SINGLE_DIGEST_LITERAL","schemaDigest":"da045a1c29a888ab255e1782f67d6ef49bbb1e6880664c530ca41c9a0e080b99","sourceDigest":"dde70541e44f130cbc964a4db9531739c838ad6494b2b22d1aff2614ba804ddc","workerProbeEvidence":[{"authenticatedExpectedResult":true,"bodySha256":"4ecd0b72a18244d78e3f3996073b6fd9967c3a926f8d2326e0d57af1fbb7d3ef","fresh":true,"requestId":15,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"CLOSURE"},{"authenticatedExpectedResult":true,"bodySha256":"594f259e258cb34bfb65edfca01fd727a6841a2bcc0af86fe560e5ac27c25551","fresh":true,"requestId":14,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"EXPORT"},{"authenticatedExpectedResult":true,"bodySha256":"7a9f509bbdd8f9f2ff0b971feba9819766a90f01723a2daa7f295b70b5faf53f","fresh":true,"requestId":13,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"PUSH"}]}'::jsonb);
DO $audit$ BEGIN IF (SELECT count(*) FROM private.marketplace_audit_log WHERE entity_id='aead87c3-0d8b-50c4-9463-bdcefcaca314'::uuid AND event_type='R10_OPERATIONAL850_SOURCE_ADMITTED' AND entity_type='SYSTEM' AND actor_user_id IS NULL AND entity_version IS NULL AND detail='{"adapterVersion":"OWNER_AF_D22_EVENT_ERASURE_V1","admissionObservedAt":"2026-12-14T13:07:14.06167+00:00","approvalContinuitySha256":"71e005692d8154fcef1a326d197a0e3b055f8a93c778237a67fa5fe935ab4354","captureSha256":"c882cfa18d21b56bd7211bd04803fe4562083791fef25294a3c01fe86241462f","erasureDigest":"5138e7eff0a29a4700764062863a68dd96ca35da1eb551d21c1691b234fb79a0","legacyClosureActivated":false,"legalPolicyAttested":false,"nativeConfigurationManifestSha256":"fbbccd9e62cdd71e16cecf16295d3d633c0081d6f844daa4c10934b3ecf5e41e","nativeQualificationSha256":"4e772dac61dbd040421992d36104cb8aeb994e3a64d6b9bf8def279f1f87c5c7","nativeRunId":49265610276,"nativeSourceSha":"28de5f7e014b040c8394ec2122f59aa588273bd2","ownerAuthority":["EXISTING_ISOLATED_LAB_CONTINUATION","OWNER_AF_D22","O-09","O-10"],"ownerR53ArchiveSha256":"e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c","protectedStateAtAdmission":{"classes":"5738e5b0edc1021fcb0075731f5a485091d83aba8276796e1fc00e5c28651a27","legalAcceptanceCount":0,"legalDocuments":"502b085337942cca998e7de191547cf11e5fe6c4039f01392b0615939a36dc1b","policies":"ea04a36cfce8cd77db28b4af813959b07d1e09def0aa7fa160daf8db80582e39","processorMaps":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","providerInventory":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","rules":"07f61b7d70ee04e17890fdf0118bdaf7f6c2e5b5facd8eed361b4225da7592fd"},"qualifiedPreimageLiteral":"b58700102e1b52a95ab29ff912073d34d31f6cf16b37807f4f277ca8d9cbb31c","readinessChange":"EXACT_SINGLE_DIGEST_LITERAL","schemaDigest":"da045a1c29a888ab255e1782f67d6ef49bbb1e6880664c530ca41c9a0e080b99","sourceDigest":"dde70541e44f130cbc964a4db9531739c838ad6494b2b22d1aff2614ba804ddc","workerProbeEvidence":[{"authenticatedExpectedResult":true,"bodySha256":"4ecd0b72a18244d78e3f3996073b6fd9967c3a926f8d2326e0d57af1fbb7d3ef","fresh":true,"requestId":15,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"CLOSURE"},{"authenticatedExpectedResult":true,"bodySha256":"594f259e258cb34bfb65edfca01fd727a6841a2bcc0af86fe560e5ac27c25551","fresh":true,"requestId":14,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"EXPORT"},{"authenticatedExpectedResult":true,"bodySha256":"7a9f509bbdd8f9f2ff0b971feba9819766a90f01723a2daa7f295b70b5faf53f","fresh":true,"requestId":13,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"PUSH"}]}'::jsonb)<>1 THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_AUDIT_MISSING';END IF;END $audit$;
SELECT jsonb_build_object('status','HOSTED850_SOURCE_EVENT_ERASURE_ADMITTED','sourceDigest',private.closure_source_digest_v5(),'sourceReady',private.retention_ai_source_ready(),'periodicDatasets',9,'erasureBinding',private.closure_erasure_binding_v5(),'legacyClosureBinding',private.closure_binding_v5(),'nativeRunId',49265610276,'captureSha256','c882cfa18d21b56bd7211bd04803fe4562083791fef25294a3c01fe86241462f','admissionWorkerEvidence','[{"authenticatedExpectedResult":true,"bodySha256":"4ecd0b72a18244d78e3f3996073b6fd9967c3a926f8d2326e0d57af1fbb7d3ef","fresh":true,"requestId":15,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"CLOSURE"},{"authenticatedExpectedResult":true,"bodySha256":"594f259e258cb34bfb65edfca01fd727a6841a2bcc0af86fe560e5ac27c25551","fresh":true,"requestId":14,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"EXPORT"},{"authenticatedExpectedResult":true,"bodySha256":"7a9f509bbdd8f9f2ff0b971feba9819766a90f01723a2daa7f295b70b5faf53f","fresh":true,"requestId":13,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"PUSH"}]'::jsonb,'currentState',(SELECT jsonb_build_object(
 'observedAt',statement_timestamp(),
 'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker),
 'engineSetting',current_setting('composite_type_mismatch',true),
 'sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'projectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),
 'structuralReady',(select
 (select count(*)=7 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'pin_event_revision:text:false::','proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_pending'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','changed_at:timestamp with time zone:true::','conversation_id:uuid:true::','location_revision:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_results'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','assistant_message:text:true::','context_hash:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','description:text:false::','description_depends:boolean:true::','location_revision:text:true::','title:text:false::','title_depends:boolean:true::']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:7ac64bd041337bed63050ab1d685caf1',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:da806150d17097506a9545731f95c4f3',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:5d8d1a2fb5bc8d5d7cdb93ce686ed49b',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:a12fe88a4e6e77821eaf87454dd24ab6',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and true),
 'bindings',jsonb_build_array(private.data_export_policy_binding() IS NOT NULL,private.retention_execution_binding() IS NOT NULL,private.retention_need_binding() IS NOT NULL,private.retention_legal_consent_binding() IS NOT NULL,private.retention_agreement_binding() IS NOT NULL,private.retention_upload_binding() IS NOT NULL,private.retention_core_binding() IS NOT NULL,private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NOT NULL,private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NOT NULL,private.retention_operational_binding('SECURITY_LOGS_90D') IS NOT NULL,private.closure_binding_v5() IS NOT NULL,private.closure_erasure_binding_v5() IS NOT NULL),
 'sourceRows',(SELECT count(*) FROM private.closure_source_v5),
 'erasureRows',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'protected',jsonb_build_object('policies',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.retention_policy_sets x)::text,'UTF8')),'hex'),
'rules',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY policy_id,data_class),'[]'::jsonb) FROM private.retention_policy_rules x)::text,'UTF8')),'hex'),
'classes',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.retention_data_classes x)::text,'UTF8')),'hex'),
'legalDocuments',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions x)::text,'UTF8')),'hex'),
'processorMaps',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets x)::text,'UTF8')),'hex'),
'providerInventory',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory x)::text,'UTF8')),'hex'),
'legalAcceptanceCount',(SELECT count(*) FROM public.account_legal_acceptance_events)),
 'emptyWork',jsonb_build_object(
  'exportRequests',(SELECT count(*) FROM public.data_export_requests),
  'exportArtifacts',(SELECT count(*) FROM private.data_export_artifacts),
  'retentionJobs',(SELECT count(*) FROM private.retention_jobs),
  'retentionStorageActions',(SELECT count(*) FROM private.retention_storage_actions),
  'closureExecutions',(SELECT count(*) FROM private.closure_executions_v5),
  'storageObjects',(SELECT count(*) FROM storage.objects)),
 'workerJob',(SELECT jsonb_build_object('jobId',jobid,'jobName',jobname,'schedule',schedule,
  'command',command,'active',active,'database',database,'username',username)
  FROM cron.job WHERE jobname='uskoci_edge_workers'),
 'pushTrigger',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
  AND tgname='trg_wake_push_on_delivery' AND NOT tgisinternal),
 'vaultNames',jsonb_build_object('workerKey',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key'),
  'baseUrl',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')),
 'pushReadiness',(SELECT jsonb_build_object('senderVersion',sender_version,'observation',observation,
  'observedAt',observed_at,'lastSuccessAt',last_success_at,
  'freshEnabled',sender_version='PRE_V3_PUSH_READINESS_V1'
    AND (observation='PROBE_ENABLED' OR (observation='TICK_OK' AND last_success_at=observed_at))
    AND observed_at>statement_timestamp()-interval '300 seconds' AND observed_at<=statement_timestamp())
   FROM private.push_runtime_readiness WHERE singleton),
 'probeProofs',(SELECT NULL::jsonb))),'transportScope','CURRENT_DATABASE_STATUS_AND_HISTORICAL_ADMISSION_PROBES_NOT_PERMANENT_PROVIDER_CERTIFICATION') AS hosted_activation_readback;
NOTIFY pgrst,'reload schema';
COMMIT;
