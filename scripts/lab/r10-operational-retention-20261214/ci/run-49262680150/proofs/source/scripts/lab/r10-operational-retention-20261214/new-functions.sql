-- Narrow successor to reviewed CORE844; no policy is activated by this source.
CREATE OR REPLACE FUNCTION private.retention_operational_binding(p_dataset text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;m jsonb;expected jsonb;k text;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 CASE p_dataset
 WHEN 'TECHNICAL_LOGS_30D' THEN k:='technicalLogs';expected:='{"schemaVersion":1,"adapterVersion":"R53_TECHNICAL_LOGS_V1","dataset":"TECHNICAL_LOGS_30D","dataClass":"AUDIT_SECURITY_LOGS","action":"DELETE_SETTLED_OPERATIONS","trigger":"SERVER_EVENT_CREATED_AT","scope":"SETTLED_EXPORT_RETENTION_EVENTS_ONLY","retentionSeconds":2592000}'::jsonb;
 WHEN 'NOTIFICATION_TECHNICAL_30D' THEN k:='notificationTechnical';expected:='{"schemaVersion":1,"adapterVersion":"R53_NOTIFICATION_TECHNICAL_V1","dataset":"NOTIFICATION_TECHNICAL_30D","dataClass":"NOTIFICATION_DELIVERY","action":"MINIMIZE_TERMINAL_TRANSPORT_PRESERVE_REPLAY","trigger":"SERVER_EVENT_CREATED_AT","scope":"PUSH_ONLY_TERMINAL_TRANSPORT","retentionSeconds":2592000}'::jsonb;
 WHEN 'SECURITY_LOGS_90D' THEN k:='securityLogs';expected:='{"schemaVersion":1,"adapterVersion":"R53_SECURITY_ACCESS_LOGS_V1","dataset":"SECURITY_LOGS_90D","dataClass":"AUDIT_SECURITY_LOGS","action":"DELETE_ACCESS_LOGS_PRESERVE_CASES","trigger":"SERVER_EVENT_CREATED_AT","scope":"OPERATOR_ACCESS_AND_BLOCK_EVENTS_ONLY","retentionSeconds":7776000}'::jsonb;
 ELSE RETURN NULL;END CASE;
 SELECT retention_execution->k INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF m IS DISTINCT FROM expected OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes
  WHERE code=expected->>'dataClass' AND active AND required)
  OR NOT EXISTS(SELECT 1 FROM private.retention_policy_rules
   WHERE policy_id=(b->>'policyId')::uuid AND data_class=expected->>'dataClass')
 THEN RETURN NULL;END IF;
 -- The existing content SHA covers these exact subordinate adapters as well as
 -- the unchanged fifteen approved data-class rules and active Privacy document.
 RETURN (b-'retentionSeconds')||expected;
END $function$;


CREATE OR REPLACE FUNCTION private.retention_operational_candidate(p_relation text,p_row jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE dataset text;kind text;op text:='DELETE';patch jsonb;created timestamptz;due timestamptz;
 owners uuid[]:=ARRAY[]::uuid[];actor uuid;subject uuid;seconds integer;v jsonb;
 d public.notification_deliveries;e public.user_activity_events;r public.data_export_requests;
 j private.retention_jobs;c private.support_cases_v5;pair private.account_blocks;admission jsonb;
BEGIN
 IF jsonb_typeof(p_row) IS DISTINCT FROM 'object' OR p_row->>'id' IS NULL
  OR NOT coalesce(pg_input_is_valid(p_row->>'created_at','timestamp with time zone'),false) THEN RETURN NULL;END IF;
 created:=(p_row->>'created_at')::timestamptz;
 IF NOT isfinite(created) OR created>clock_timestamp() THEN RETURN NULL;END IF;
 IF p_relation='private.marketplace_audit_log' THEN
  actor:=(p_row->>'actor_user_id')::uuid;subject:=(p_row->>'entity_id')::uuid;
  IF p_row->>'event_type' IN('DATA_EXPORT_REQUESTED','DATA_EXPORT_PROCESSING','DATA_EXPORT_READY','DATA_EXPORT_ATTEMPT_FAILED','DATA_EXPORT_ARTIFACT_DELETED','DATA_EXPORT_CLEANUP_RETRY','DATA_EXPORT_EXPIRED','DATA_EXPORT_CANCELLED','DATA_EXPORT_REVOKED','DATA_EXPORT_DOWNLOAD_AUTHORIZED') AND p_row->>'entity_type'='SYSTEM' AND subject IS NOT NULL THEN
   dataset:='TECHNICAL_LOGS_30D';kind:='EXPORT';seconds:=2592000;
   SELECT * INTO r FROM public.data_export_requests WHERE id=subject;
   IF FOUND THEN
    IF actor IS DISTINCT FROM r.account_id OR r.status NOT IN('CANCELLED','FAILED','EXPIRED')
     OR r.export_next_attempt_at IS NOT NULL THEN RETURN NULL;END IF;
    owners:=array_append(owners,r.account_id);
   END IF;
   -- A log is not the receipt or the physical cleanup authority. Keep it while
   -- even one producer/cleanup outcome still needs reconciliation.
   IF EXISTS(SELECT 1 FROM private.data_export_artifacts a WHERE a.receipt_id=subject
    AND(a.cleanup_deleted IS DISTINCT FROM true OR a.cleanup_lease_until>clock_timestamp()
     OR a.download_grant_expires_at>clock_timestamp())) THEN RETURN NULL;END IF;
   owners:=array_append(owners,actor);
  ELSIF p_row->>'event_type' IN('RETENTION_JOB_CLAIMED','RETENTION_DELETE_COMPLETED','RETENTION_DELETE_DEFERRED','RETENTION_LEGAL_CONSENT_DELETED') AND p_row->>'entity_type'='SYSTEM' THEN
   dataset:='TECHNICAL_LOGS_30D';kind:='RETENTION';seconds:=2592000;
   IF p_row->>'event_type'='RETENTION_LEGAL_CONSENT_DELETED' THEN
    IF subject IS NOT NULL OR actor IS NOT NULL THEN RETURN NULL;END IF;
   ELSE
    IF subject IS NULL OR actor IS NOT NULL THEN RETURN NULL;END IF;
    SELECT * INTO j FROM private.retention_jobs WHERE id=subject;
    IF FOUND THEN
     IF j.status<>'SUCCEEDED' OR j.mutation_certificate IS NOT NULL THEN RETURN NULL;END IF;
     owners:=array_append(owners,j.account_id);
    END IF;
    IF EXISTS(SELECT 1 FROM private.retention_storage_actions a WHERE a.job_id=subject AND a.state<>'VERIFIED')
    THEN RETURN NULL;END IF;
   END IF;
  ELSIF p_row->>'event_type' IN('ACCOUNT_BLOCKED','ACCOUNT_UNBLOCKED') AND p_row->>'entity_type'='ACCOUNT'
   AND actor IS NOT NULL AND subject IS NOT NULL AND actor<>subject THEN
   dataset:='SECURITY_LOGS_90D';kind:='BLOCK';seconds:=7776000;owners:=ARRAY[actor,subject];
   SELECT * INTO pair FROM private.account_blocks WHERE blocker_account_id=actor AND blocked_account_id=subject;
   -- Current block state and command receipts remain untouched. An unknown
   -- historical audit row is never treated as the only disposable authority.
   IF NOT FOUND OR p_row->>'entity_version' IS NULL OR pair.revision<(p_row->>'entity_version')::integer
    OR (p_row->>'entity_version')::integer<1 THEN RETURN NULL;END IF;
   IF EXISTS(SELECT 1 FROM private.safety_reports sr
    WHERE ((sr.reporter_account_id=actor AND sr.target_account_id=subject)
      OR(sr.reporter_account_id=subject AND sr.target_account_id=actor))
     AND(sr.status<>'RESOLVED' OR EXISTS(SELECT 1 FROM private.support_cases_v5 sc
      WHERE sc.safety_report_id=sr.id AND sc.status<>'CLOSED'))) THEN RETURN NULL;END IF;
  ELSE RETURN NULL;END IF;
 ELSIF p_relation='private.support_operator_audit_v5' THEN
  IF p_row->>'action' NOT IN('DETAIL_READ','MEDIA_READ','MARK_READ','INBOX_OPERATOR','INBOX_SAFETY') THEN RETURN NULL;END IF;
  dataset:='SECURITY_LOGS_90D';kind:='SUPPORT_ACCESS';seconds:=7776000;
  actor:=(p_row->>'actor_account_id')::uuid;subject:=(p_row->>'case_id')::uuid;owners:=ARRAY[actor];
  IF actor IS NULL OR ((p_row->>'action' IN('DETAIL_READ','MEDIA_READ','MARK_READ'))<>(subject IS NOT NULL)) THEN RETURN NULL;END IF;
  IF subject IS NOT NULL THEN
   SELECT * INTO c FROM private.support_cases_v5 WHERE id=subject;
   IF NOT FOUND OR (NOT c.ordinary AND c.status<>'CLOSED') THEN RETURN NULL;END IF;
   owners:=array_append(owners,c.account_id);
  END IF;
  -- Case/decision/evidence/appeal/command rows and grant-change audit actions
  -- are deliberately not this read-access subtype.
 ELSIF p_relation IN('public.notification_push_attempts','public.notification_deliveries') THEN
  dataset:='NOTIFICATION_TECHNICAL_30D';kind:='PUSH';seconds:=2592000;
  subject:=CASE WHEN p_relation='public.notification_push_attempts' THEN (p_row->>'delivery_id')::uuid ELSE (p_row->>'id')::uuid END;
  SELECT * INTO d FROM public.notification_deliveries WHERE id=subject;
  IF NOT FOUND OR d.channel<>'PUSH' THEN RETURN NULL;END IF;
  SELECT * INTO e FROM public.user_activity_events WHERE id=d.event_id;
  IF NOT FOUND OR e.recipient_user_id<>d.recipient_user_id OR e.recipient_role<>d.recipient_role THEN RETURN NULL;END IF;
  owners:=ARRAY[d.recipient_user_id];actor:=d.recipient_user_id;
  IF EXISTS(SELECT 1 FROM private.support_evidence_v5 z
   WHERE z.source_id=e.entity_id AND z.source_kind IN('NEED','AGREEMENT','MESSAGE','GROUP_MESSAGE'))
   OR EXISTS(SELECT 1 FROM private.safety_reports sr
    WHERE(sr.need_id=e.entity_id OR sr.agreement_id=e.entity_id) AND(sr.status<>'RESOLVED'
     OR EXISTS(SELECT 1 FROM private.support_cases_v5 sc WHERE sc.safety_report_id=sr.id AND sc.status<>'CLOSED')))
  THEN RETURN NULL;END IF;
  IF p_relation='public.notification_push_attempts' THEN
   IF p_row->>'transport_state' NOT IN('PROVIDER_ACCEPTED','FINAL','UNKNOWN','SUPPRESSED')
    OR p_row->>'lease_id' IS NOT NULL
    OR coalesce((p_row->>'lease_until')::timestamptz>clock_timestamp(),false)
    OR coalesce((p_row->>'next_attempt_at')::timestamptz>clock_timestamp(),false) THEN RETURN NULL;END IF;
   admission:=p_row->'single_target_admission';
   IF admission='null'::jsonb THEN admission:=NULL;END IF;
   IF admission IS NOT NULL AND admission->>'schema'='PUSH_SINGLE_TARGET_V1' THEN
    IF (admission->>'receiptDeadline')::timestamptz>clock_timestamp() THEN RETURN NULL;END IF;
    admission:=jsonb_build_object('schema','PUSH_SINGLE_TARGET_RETIRED_V1',
     'authorizationId',p_row->>'single_target_authorization_id',
     'inputSha256',encode(extensions.digest(admission::text,'sha256'),'hex'));
   ELSIF admission IS NOT NULL AND admission->>'schema'<>'PUSH_SINGLE_TARGET_RETIRED_V1' THEN RETURN NULL;END IF;
   IF admission IS NULL AND d.push_started_at IS NOT NULL THEN
    -- The preserved parent push_started_at and dedupe identity fence every
    -- normal re-send path. No device-level receipt is still needed here.
    op:='DELETE';
   ELSE
    op:='UPDATE';patch:=jsonb_build_object('device_id',NULL,'device_revision',NULL,'provider_ticket_id',NULL,
     'error_code',NULL,'lease_id',NULL,'lease_until',NULL,'next_attempt_at',NULL,
     'ticket_received_at',NULL,'receipt_checked_at',NULL,'last_claimed_at',NULL,'rejected_ticket_ids','[]'::jsonb,
     'single_target_admission',admission,
     'single_target_claimed_at',CASE WHEN admission IS NOT NULL THEN coalesce(p_row->'single_target_claimed_at',p_row->'created_at') ELSE 'null'::jsonb END);
    -- A JSON null is not SQL NULL when coalescing an original row document.
    IF admission IS NOT NULL AND patch->'single_target_claimed_at'='null'::jsonb
    THEN patch:=patch||jsonb_build_object('single_target_claimed_at',p_row->'created_at');END IF;
   END IF;
  ELSE
   IF (d.push_started_at IS NULL AND d.state NOT IN('FAILED_FINAL','EXPIRED','SUPPRESSED'))
    OR EXISTS(SELECT 1 FROM public.notification_push_attempts a WHERE a.delivery_id=d.id
      AND(a.transport_state IS NULL OR a.transport_state NOT IN('PROVIDER_ACCEPTED','FINAL','UNKNOWN','SUPPRESSED')
       OR a.lease_id IS NOT NULL OR a.lease_until>clock_timestamp() OR a.next_attempt_at>clock_timestamp()))
   THEN RETURN NULL;END IF;
   op:='UPDATE';patch:=jsonb_build_object('title','','body','');
  END IF;
 ELSE RETURN NULL;END IF;
 due:=created+make_interval(secs=>seconds);
 IF due>clock_timestamp() OR (op='UPDATE' AND (p_row||patch)=p_row) THEN RETURN NULL;END IF;
 SELECT coalesce(array_agg(DISTINCT x ORDER BY x),ARRAY[]::uuid[]) INTO owners FROM unnest(owners) q(x) WHERE x IS NOT NULL;
 IF EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.active AND h.conversation_id IS NULL AND h.account_id=ANY(owners))
  OR EXISTS(SELECT 1 FROM private.account_closure_requests z WHERE z.account_id=ANY(owners) AND z.state IN('READY','EXECUTING','FAILED'))
  OR EXISTS(SELECT 1 FROM private.closure_executions_v5 z WHERE z.account_id=ANY(owners) AND z.state='EXECUTING')
 THEN RETURN NULL;END IF;
 v:=jsonb_build_object('relation',p_relation,'rowId',p_row->>'id','dataset',dataset,'kind',kind,'operation',op,
  'createdAt',created,'dueAt',due,'retentionSeconds',seconds,'owners',to_jsonb(owners),'actor',actor,'subject',subject,
  'patch',patch,'beforeSha256',encode(extensions.digest(p_row::text,'sha256'),'hex'));
 RETURN v;
END $function$;


CREATE OR REPLACE FUNCTION private.retention_operational_lock(v jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid;subject uuid:=(v->>'subject')::uuid;kind text:=v->>'kind';
BEGIN
 IF v IS NULL OR kind NOT IN('EXPORT','RETENTION','BLOCK','SUPPORT_ACCESS','PUSH') THEN RETURN false;END IF;
 -- These are the existing producer serializers. NOWAIT/SKIP LOCKED keeps a
 -- busy or protected old row from hiding a later independent due row.
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 IF kind='PUSH' AND NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) THEN RETURN false;END IF;
 IF kind IN('BLOCK','SUPPORT_ACCESS','PUSH') THEN
  IF NOT pg_try_advisory_xact_lock_shared(private.support_operator_key_v5()) THEN RETURN false;END IF;
  BEGIN
   -- Safety-report admission has no common per-pair writer lock. This short
   -- nonwaiting fence is required to recheck actual evidence without a race.
   LOCK TABLE private.safety_reports,private.support_evidence_v5 IN SHARE MODE NOWAIT;
  EXCEPTION WHEN lock_not_available THEN RETURN false;END;
 END IF;
 FOR u IN SELECT value::uuid FROM jsonb_array_elements_text(v->'owners') ORDER BY value LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(u))
   OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||u::text,0))
  THEN RETURN false;END IF;
  IF kind='EXPORT' AND NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:data-export:'||u::text,0)) THEN RETURN false;END IF;
 END LOOP;
 IF kind='PUSH' THEN
  PERFORM 1 FROM public.notification_deliveries WHERE id=subject FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
 ELSIF kind='EXPORT' THEN
  IF EXISTS(SELECT 1 FROM public.data_export_requests WHERE id=subject) THEN
   PERFORM 1 FROM public.data_export_requests WHERE id=subject FOR UPDATE SKIP LOCKED;
   IF NOT FOUND THEN RETURN false;END IF;
  END IF;
 ELSIF kind='RETENTION' AND subject IS NOT NULL THEN
  IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=subject) THEN
   PERFORM 1 FROM private.retention_jobs WHERE id=subject FOR UPDATE SKIP LOCKED;
   IF NOT FOUND THEN RETURN false;END IF;
  END IF;
 ELSIF kind='BLOCK' THEN
  IF NOT pg_try_advisory_xact_lock(private.safety_pair_key((v->>'actor')::uuid,subject)) THEN RETURN false;END IF;
  PERFORM 1 FROM private.account_blocks WHERE blocker_account_id=(v->>'actor')::uuid AND blocked_account_id=subject FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
 ELSIF kind='SUPPORT_ACCESS' AND subject IS NOT NULL THEN
  PERFORM 1 FROM private.support_cases_v5 WHERE id=subject FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
 END IF;
 RETURN true;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_operational_delete_allowed(rel oid,before_row jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE v jsonb;b jsonb;locked jsonb;
BEGIN
 -- The immutable trigger supplies OLD itself. There is no writable GUC,
 -- operator flag, payload-wide exception or fabricated retention job.
 IF rel<>'private.support_operator_audit_v5'::regclass OR pg_trigger_depth()<1
  OR(auth.role() IS DISTINCT FROM 'service_role' AND session_user<>'postgres') THEN RETURN false;END IF;
 v:=private.retention_operational_candidate('private.support_operator_audit_v5',before_row);
 IF v IS NULL OR v->>'dataset'<>'SECURITY_LOGS_90D' OR v->>'operation'<>'DELETE'
  OR NOT private.retention_operational_lock(v) THEN RETURN false;END IF;
 b:=private.retention_operational_binding('SECURITY_LOGS_90D');
 locked:=private.retention_operational_candidate('private.support_operator_audit_v5',before_row);
 RETURN b IS NOT NULL AND coalesce(private.retention_ai_source_ready(),false) AND locked=v;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_operational_apply_row(p_relation text,p_row_id text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE rel regclass;id_type text;before_row jsonb;locked_row jsonb;v jsonb;fresh jsonb;b jsonb;binding_after jsonb;
 after_row jsonb;assignment text;changed integer;
BEGIN
 IF(auth.role() IS DISTINCT FROM 'service_role' AND session_user<>'postgres') THEN RETURN false;END IF;
 IF p_relation NOT IN('private.marketplace_audit_log','private.support_operator_audit_v5',
  'public.notification_push_attempts','public.notification_deliveries') THEN RETURN false;END IF;
 rel:=p_relation::regclass;id_type:=CASE WHEN p_relation='private.marketplace_audit_log' THEN 'bigint' ELSE 'uuid' END;
 -- Only these four exact relations are executable. Text IDs preserve the
 -- existing bigint audit identity; no float or new surrogate identity is used.
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1::%s',rel,id_type) INTO before_row USING p_row_id;
 IF before_row IS NULL THEN RETURN false;END IF;
 v:=private.retention_operational_candidate(p_relation,before_row);
 IF v IS NULL OR NOT private.retention_operational_lock(v) THEN RETURN false;END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1::%s FOR UPDATE SKIP LOCKED',rel,id_type)
  INTO locked_row USING p_row_id;
 IF locked_row IS NULL OR locked_row IS DISTINCT FROM before_row THEN RETURN false;END IF;
 fresh:=private.retention_operational_candidate(p_relation,locked_row);
 b:=private.retention_operational_binding(v->>'dataset');
 IF fresh IS DISTINCT FROM v OR b IS NULL OR NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN false;END IF;
 -- Pure database work commits with this transaction. A crash rolls it all
 -- back; a retry sees the same row or its canonical minimal receipt.
 IF v->>'operation'='DELETE' THEN
  EXECUTE format('DELETE FROM %s t WHERE id=$1::%s AND to_jsonb(t)=$2',rel,id_type) USING p_row_id,locked_row;
 ELSE
  after_row:=locked_row||(v->'patch');
  SELECT string_agg(format('%1$I=x.%1$I',key),',' ORDER BY key) INTO assignment FROM jsonb_object_keys(v->'patch') k(key);
  EXECUTE format('UPDATE %s t SET %s FROM jsonb_populate_record(NULL::%s,$3) x WHERE t.id=$1::%s AND to_jsonb(t)=$2',rel,assignment,rel,id_type)
   USING p_row_id,locked_row,after_row;
 END IF;
 GET DIAGNOSTICS changed=ROW_COUNT;
 binding_after:=private.retention_operational_binding(v->>'dataset');
 IF binding_after IS NULL OR binding_after->>'sha256' IS DISTINCT FROM b->>'sha256'
  OR NOT coalesce(private.retention_ai_source_ready(),false) THEN
  RAISE EXCEPTION 'RETENTION_OPERATIONAL_AUTHORIZATION_CHANGED' USING ERRCODE='55000';
 END IF;
 RETURN changed=1;
END $function$;


CREATE OR REPLACE FUNCTION private.retention_operational_maintenance(p_batch integer DEFAULT 25)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE target record;candidate record;changed integer;deferred integer;outcomes jsonb:='{}'::jsonb;
 budget integer:=greatest(1,least(coalesce(p_batch,25),25));
BEGIN
 IF(auth.role() IS DISTINCT FROM 'service_role' AND session_user<>'postgres') THEN
  RETURN jsonb_build_object('state','NOT_ADMITTED','mutatedRows',0);
 END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN
  RETURN jsonb_build_object('state','NOT_READY','code','SOURCE_NOT_READY','mutatedRows',0);
 END IF;
 IF private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NULL
  AND private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NULL
  AND private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL THEN
  RETURN jsonb_build_object('state','NOT_READY','code','POLICY_NOT_READY','mutatedRows',0);
 END IF;
 FOR target IN SELECT * FROM(VALUES
  ('private.marketplace_audit_log','(event_type IN(''DATA_EXPORT_REQUESTED'',''DATA_EXPORT_PROCESSING'',''DATA_EXPORT_READY'',''DATA_EXPORT_ATTEMPT_FAILED'',''DATA_EXPORT_ARTIFACT_DELETED'',''DATA_EXPORT_CLEANUP_RETRY'',''DATA_EXPORT_EXPIRED'',''DATA_EXPORT_CANCELLED'',''DATA_EXPORT_REVOKED'',''DATA_EXPORT_DOWNLOAD_AUTHORIZED'',''RETENTION_JOB_CLAIMED'',''RETENTION_DELETE_COMPLETED'',''RETENTION_DELETE_DEFERRED'',''RETENTION_LEGAL_CONSENT_DELETED'') AND created_at<=clock_timestamp()-interval ''2592000 seconds'') OR(event_type IN(''ACCOUNT_BLOCKED'',''ACCOUNT_UNBLOCKED'') AND created_at<=clock_timestamp()-interval ''7776000 seconds'')'),
  ('public.notification_push_attempts','transport_state IN(''PROVIDER_ACCEPTED'',''FINAL'',''UNKNOWN'',''SUPPRESSED'') AND(single_target_admission->>''schema'') IS DISTINCT FROM ''PUSH_SINGLE_TARGET_RETIRED_V1'' AND created_at<=clock_timestamp()-interval ''2592000 seconds'''),
  ('public.notification_deliveries','channel=''PUSH'' AND(title<>'''' OR body<>'''') AND created_at<=clock_timestamp()-interval ''2592000 seconds'''),
  ('private.support_operator_audit_v5','action IN(''DETAIL_READ'',''MEDIA_READ'',''MARK_READ'',''INBOX_OPERATOR'',''INBOX_SAFETY'') AND created_at<=clock_timestamp()-interval ''7776000 seconds''')
 )q(relation_name,predicate) LOOP
  changed:=0;deferred:=0;
  FOR candidate IN EXECUTE format('SELECT id::text AS row_id FROM %s WHERE %s ORDER BY created_at,id',target.relation_name::regclass,target.predicate) LOOP
   IF private.retention_operational_apply_row(target.relation_name,candidate.row_id)
    THEN changed:=changed+1;ELSE deferred:=deferred+1;END IF;
   -- Bound real mutations per existing subtype, not the first inspected rows.
   -- Protected or busy rows cannot starve a later unrelated due record.
   EXIT WHEN changed>=budget;
  END LOOP;
  outcomes:=outcomes||jsonb_build_object(target.relation_name,jsonb_build_object('mutatedRows',changed,'deferred',deferred));
 END LOOP;
 RETURN jsonb_build_object('state','COMPLETED_SCAN','relations',outcomes,'databaseTransactionOnly',true,
  'supportCaseOrEvidenceDeleted',false,'businessRecoveryReceiptsDeleted',false,'newExternalAction',false);
END $function$;
