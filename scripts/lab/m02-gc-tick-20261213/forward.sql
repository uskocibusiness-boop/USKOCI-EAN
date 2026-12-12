BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $preflight$ BEGIN
 IF md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.marketplace_tick(integer,timestamp with time zone)'))) IS DISTINCT FROM '10916563ac35d067e50546609faddbdf'
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.dispatch_match_fact_gc_v1(integer)'))) IS DISTINCT FROM 'f90627f3bb73657ab3659f65d7e0fe86'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '963f372a22bdfb18453f2f2511b2fa41c538b27ff57db9b447c3181c39b7ae67'
 THEN RAISE EXCEPTION 'M02_GC_TICK_PREFLIGHT'; END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION private.marketplace_tick(p_batch integer DEFAULT 25, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare expiry jsonb;dispatch jsonb;completion jsonb;export_maintenance jsonb;retention_maintenance jsonb;ai_turn_sweep jsonb;match_fact_gc jsonb;
begin
 expiry:=private.expire_lifecycle(p_at);
 -- Distribution drains independently, so publishing never waits for its audience.
 dispatch:=jsonb_build_object('status','OWN_JOB');
 completion:=to_jsonb(public.rpc_tick_auto_completion());export_maintenance:=private.data_export_maintenance(p_batch);
 retention_maintenance:=private.retention_maintenance(p_batch);
 ai_turn_sweep:=private.ai_turn_sweep_v5(p_at);
 -- Reuse the existing maintenance tick. The bounded GC keeps pending publication
 -- facts, latest revisions and legal holds, and yields when its lock is busy.
 match_fact_gc:=private.dispatch_match_fact_gc_v1(least(p_batch,500));
 return jsonb_build_object('at',p_at,'expiry',expiry,'dispatch',dispatch,'completion',completion,'authoritative',true,
 'exportMaintenance',export_maintenance,'retentionMaintenance',retention_maintenance,'aiTurnSweep',ai_turn_sweep,'matchFactGc',match_fact_gc);
end $function$;
DO $postflight$ BEGIN
 IF md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.dispatch_match_fact_gc_v1(integer)'))) IS DISTINCT FROM 'f90627f3bb73657ab3659f65d7e0fe86'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '963f372a22bdfb18453f2f2511b2fa41c538b27ff57db9b447c3181c39b7ae67'
  OR NOT private.retention_ai_source_ready()
  OR NOT EXISTS(SELECT 1 FROM cron.job WHERE jobname='uskoci_marketplace_tick' AND command='select private.marketplace_tick(25);')
 THEN RAISE EXCEPTION 'M02_GC_TICK_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
